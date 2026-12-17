import json
import os
from collections.abc import Callable
from datetime import UTC, datetime, timedelta
from pathlib import Path
from typing import Any

import articles
import functions_framework
from cloudevents.http import CloudEvent
from google.cloud import bigquery, storage

# The upload sends raw/<group>/<upload-date>/_READY after the group's files:
# only the marker means the folder is complete.
MARKER = "_READY"
RAW_PREFIX = "raw/"
PROCESSED_PREFIX = "processed/"

# A retried event keeps its original time; past this age the failure is permanent.
MAX_EVENT_AGE = timedelta(minutes=15)

# The files of each group. A missing file fails the run instead of shrinking the group.
GROUPS = {
    "articles": ("articles.json", "article_categories.json"),
    "blogs": (
        "blog_posts.json",
        "blog_tags.json",
        "blog_categories.json",
        "members.json",
    ),
}

# Group-specific cleaning, by file; every other file is only unwrapped.
CLEANERS: dict[str, Callable[[list[dict]], list[dict]]] = {
    "articles.json": articles.clean,
}

# The record key of each wrapped export: `items` (articles), `_items` (members).
WRAPPER_KEYS = ("items", "_items")

# Replace the rows, keep the schema that Terraform manages.
LOAD_CONFIG = bigquery.LoadJobConfig(
    source_format=bigquery.SourceFormat.NEWLINE_DELIMITED_JSON,
    write_disposition=bigquery.WriteDisposition.WRITE_TRUNCATE_DATA,
)

DATA_CHECKS = Path(__file__).with_name("data_checks.sql")


def log(severity: str, message: str) -> None:
    """
    Print one JSON log line; Cloud Logging reads `severity` as the log level.

    Parameters
    ----------
    severity
        The log level, e.g. `WARNING` or `ERROR`.
    message
        The text of the entry.
    """
    print(json.dumps({"severity": severity, "message": message}))


def is_marker(name: str) -> bool:
    """
    Return whether an object name is a group's `_READY` marker.

    Parameters
    ----------
    name
        The object name from the Cloud Storage event.

    Returns
    -------
    bool
        True only for `raw/<group>/<upload-date>/_READY`.
    """
    parts = name.split("/")
    return len(parts) == 4 and name.startswith(RAW_PREFIX) and parts[-1] == MARKER


def is_too_old(event_time: datetime, now: datetime) -> bool:
    """
    Return whether an event is older than the retry limit.

    Parameters
    ----------
    event_time
        The time the event was first sent, timezone-aware.
    now
        The current time, timezone-aware.

    Returns
    -------
    bool
        True when the event is older than `MAX_EVENT_AGE`.
    """
    return now - event_time > MAX_EVENT_AGE


def unwrap(file_name: str, data: Any) -> list[dict]:
    """
    Return the records of one export, without the Wix wrapper.

    Parameters
    ----------
    file_name
        The raw file name, for the error message.
    data
        The parsed JSON: a list, or an object with `items` or `_items`.

    Returns
    -------
    list[dict]
        The records.

    Raises
    ------
    ValueError
        If the export has neither layout.
    """
    if isinstance(data, list):
        return data
    if isinstance(data, dict):
        for key in WRAPPER_KEYS:
            if isinstance(data.get(key), list):
                return data[key]
    raise ValueError(f"{file_name}: unknown export layout")


def to_ndjson(records: list[dict]) -> str:
    """
    Return the records as newline-delimited JSON, the layout BigQuery loads.

    Parameters
    ----------
    records
        The records to write.

    Returns
    -------
    str
        One JSON object per line, ending with a newline.
    """
    return "".join(json.dumps(record, ensure_ascii=False) + "\n" for record in records)


def clean_file(file_name: str, text: str) -> str:
    """
    Return one raw export as cleaned NDJSON.

    Parameters
    ----------
    file_name
        The raw file name, which selects the group-specific cleaning.
    text
        The raw file content.

    Returns
    -------
    str
        The NDJSON content.
    """
    records = unwrap(file_name, json.loads(text))
    cleaner = CLEANERS.get(file_name)
    if cleaner is not None:
        records = cleaner(records)
    return to_ndjson(records)


def processed_name(raw_name: str) -> str:
    """
    Return the output name of a raw file.

    Parameters
    ----------
    raw_name
        For example `raw/articles/2026-12-15/articles.json`.

    Returns
    -------
    str
        For example `processed/articles/2026-12-15/articles.ndjson`.
    """
    name = PROCESSED_PREFIX + raw_name.removeprefix(RAW_PREFIX)
    return name.removesuffix(".json") + ".ndjson"


def handle(
    name: str,
    event_time: datetime,
    read: Callable[[str], str],
    write: Callable[[str, str], None],
) -> list[str]:
    """
    Clean a complete group when its marker arrives; ignore every other event.

    Parameters
    ----------
    name
        The object name from the event.
    event_time
        The time the event was first sent, timezone-aware.
    read
        Returns the content of an object by name.
    write
        Writes content to an object by name, replacing it.

    Returns
    -------
    list[str]
        The names written; empty when the event is ignored.

    Raises
    ------
    ValueError
        If the marker's folder names an unknown group.
    """
    if not is_marker(name):
        return []
    if is_too_old(event_time, datetime.now(UTC)):
        log(
            "WARNING", f"{name}: event from {event_time.isoformat()} dropped as too old"
        )
        return []

    folder = name.removesuffix(MARKER)
    group = folder.split("/")[1]
    if group not in GROUPS:
        raise ValueError(f"{name}: unknown group {group!r}")

    written = []
    for file_name in GROUPS[group]:
        output = processed_name(folder + file_name)
        # Fixed output names: a repeated event overwrites, so the run is idempotent.
        write(output, clean_file(file_name, read(folder + file_name)))
        written.append(output)
    return written


def table_name(processed: str) -> str:
    """
    Return the staging table of a processed file.

    Parameters
    ----------
    processed
        For example `processed/articles/2026-12-15/articles.ndjson`.

    Returns
    -------
    str
        For example `articles`.
    """
    return processed.rsplit("/", 1)[-1].removesuffix(".ndjson")


def load_files(
    client: bigquery.Client, dataset: str, bucket: str, names: list[str]
) -> None:
    """
    Load each processed file into its staging table, replacing the rows.

    Parameters
    ----------
    client
        The BigQuery client.
    dataset
        The staging dataset, as `<project>.<dataset>`.
    bucket
        The data bucket's name.
    names
        The processed files.

    Raises
    ------
    google.api_core.exceptions.GoogleAPICallError
        If a load fails, e.g. on a field the schema does not have.
    """
    for name in names:
        table = f"{dataset}.{table_name(name)}"
        job = client.load_table_from_uri(
            f"gs://{bucket}/{name}", table, job_config=LOAD_CONFIG
        )
        job.result()
        log("INFO", f"{name}: {job.output_rows} rows loaded into {table}")


def failed_checks(
    client: bigquery.Client, dataset: str, tables: set[str]
) -> list[dict[str, Any]]:
    """
    Return the data checks with failures on the given tables.

    Parameters
    ----------
    client
        The BigQuery client.
    dataset
        The staging dataset, as `<project>.<dataset>`; the query's default.
    tables
        The tables just loaded.

    Returns
    -------
    list[dict[str, Any]]
        One row per failed check: `check_name`, `table_name`, `failures`.
    """
    config = bigquery.QueryJobConfig(default_dataset=dataset)
    rows = client.query(DATA_CHECKS.read_text(), job_config=config).result()
    # The other group may not be loaded yet: its empty tables are not a failure here.
    return [
        dict(row.items())
        for row in rows
        if row["table_name"].split(".")[0] in tables and row["failures"] > 0
    ]


@functions_framework.cloud_event
def handle_event(cloud_event: CloudEvent) -> None:
    """
    Run `handle` on one Cloud Storage event, with the event's bucket as storage.

    Parameters
    ----------
    cloud_event
        The `object.v1.finalized` event that Eventarc delivers.

    Raises
    ------
    Exception
        From `handle` or a load; the error makes Eventarc retry the event.
    """
    data = cloud_event.data
    bucket = storage.Client().bucket(data["bucket"])

    def read(name: str) -> str:
        return bucket.blob(name).download_as_text()

    def write(name: str, text: str) -> None:
        bucket.blob(name).upload_from_string(text)

    # The event time stays the same on every retry, so the age limit holds.
    written = handle(
        data["name"], datetime.fromisoformat(cloud_event["time"]), read, write
    )
    if not written:
        return

    # Terraform sets both; the load jobs must run in the dataset's location.
    client = bigquery.Client(location=os.environ["BQ_LOCATION"])
    dataset = f"{client.project}.{os.environ['STAGING_DATASET']}"
    load_files(client, dataset, data["bucket"], written)

    # A failed check is logged, not raised: a retry would load the same data.
    for row in failed_checks(client, dataset, {table_name(n) for n in written}):
        log(
            "ERROR",
            f"data check {row['check_name']} failed on {row['table_name']}: "
            f"{row['failures']} failures",
        )
