import json
import shutil
from datetime import UTC, datetime, timedelta
from pathlib import Path
from typing import Any

import main
import pytest
from cloudevents.http import CloudEvent

DUMMY_RAW = Path(__file__).parents[2] / "data/dummy_raw"
UPLOAD_DATE = "2026-12-15"
BUCKET_NAME = "content-pipeline-dev-data-0a1b2c3d"
PROJECT = "test-project"
STAGING_DATASET = "content_pipeline_dev_staging"


class FakeBlob:
    """A Cloud Storage object backed by a local file."""

    def __init__(self, path: Path) -> None:
        self.path = path

    def download_as_text(self) -> str:
        """Return the file content."""
        return self.path.read_text()

    def upload_from_string(self, data: str) -> None:
        """Write the file, replacing it."""
        self.path.parent.mkdir(parents=True, exist_ok=True)
        self.path.write_text(data)


class FakeClient:
    """A Cloud Storage client whose only bucket is a local folder."""

    def __init__(self, root: Path) -> None:
        self.root = root

    def bucket(self, name: str) -> FakeClient:
        """Return the folder as the bucket; any other name fails."""
        assert name == BUCKET_NAME
        return self

    def blob(self, name: str) -> FakeBlob:
        """Return the object by name."""
        return FakeBlob(self.root / name)


@pytest.fixture
def bucket(tmp_path: Path) -> Path:
    """
    Return a folder laid out like the data bucket, with the dummy raw files.

    Parameters
    ----------
    tmp_path
        The pytest temporary folder.

    Returns
    -------
    Path
        The folder that stands in for the bucket.
    """
    for group in main.GROUPS:
        shutil.copytree(DUMMY_RAW / group, tmp_path / "raw" / group / UPLOAD_DATE)
    return tmp_path


def run(bucket: Path, name: str, age: timedelta = timedelta(0)) -> list[str]:
    """
    Return the names `handle` writes for one event, with the folder as the bucket.

    Parameters
    ----------
    bucket
        The folder that stands in for the bucket.
    name
        The object name of the event.
    age
        How long ago the event was sent.

    Returns
    -------
    list[str]
        The names written.
    """

    def write(object_name: str, text: str) -> None:
        path = bucket / object_name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text)

    def read(object_name: str) -> str:
        return (bucket / object_name).read_text()

    return main.handle(name, datetime.now(UTC) - age, read, write)


@pytest.mark.parametrize(
    ("name", "is_expected"),
    [
        (f"raw/articles/{UPLOAD_DATE}/_READY", True),
        (f"raw/blogs/{UPLOAD_DATE}/_READY", True),
        (f"raw/articles/{UPLOAD_DATE}/articles.json", False),
        ("raw/articles/_READY", False),
        (f"processed/articles/{UPLOAD_DATE}/_READY", False),
    ],
)
def test_is_marker(name: str, is_expected: bool) -> None:
    """Check that only a marker inside an upload folder counts."""
    assert main.is_marker(name) is is_expected


def test_is_too_old_at_the_limit() -> None:
    """Check that the limit itself is still accepted."""
    now = datetime.now(UTC)

    assert not main.is_too_old(now - main.MAX_EVENT_AGE, now)
    assert main.is_too_old(now - main.MAX_EVENT_AGE - timedelta(seconds=1), now)


@pytest.mark.parametrize(
    "data",
    [[{"a": 1}], {"items": [{"a": 1}], "totalCount": 1}, {"_items": [{"a": 1}]}],
)
def test_unwrap_each_layout(data: object) -> None:
    """Check the plain array and both Wix wrappers."""
    assert main.unwrap("file.json", data) == [{"a": 1}]


def test_unwrap_rejects_an_unknown_layout() -> None:
    """Check that an unexpected export fails instead of loading nothing."""
    with pytest.raises(ValueError, match="unknown export layout"):
        main.unwrap("file.json", {"records": []})


def test_processed_name() -> None:
    """Check that the output mirrors the raw path."""
    raw = f"raw/blogs/{UPLOAD_DATE}/members.json"

    assert main.processed_name(raw) == f"processed/blogs/{UPLOAD_DATE}/members.ndjson"


@pytest.mark.parametrize("group", list(main.GROUPS))
def test_handle_writes_one_ndjson_file_per_raw_file(bucket: Path, group: str) -> None:
    """Check that each raw file becomes NDJSON with the same records count."""
    written = run(bucket, f"raw/{group}/{UPLOAD_DATE}/_READY")

    assert len(written) == len(main.GROUPS[group])
    for file_name, output in zip(main.GROUPS[group], written, strict=True):
        raw = json.loads((DUMMY_RAW / group / file_name).read_text())
        lines = (bucket / output).read_text().splitlines()
        assert len(lines) == len(main.unwrap(file_name, raw))
        assert all(isinstance(json.loads(line), dict) for line in lines)


def test_handle_cleans_the_article_html(bucket: Path) -> None:
    """Check that the articles' NDJSON holds text, not HTML."""
    run(bucket, f"raw/articles/{UPLOAD_DATE}/_READY")
    output = bucket / f"processed/articles/{UPLOAD_DATE}/articles.ndjson"

    for line in output.read_text().splitlines():
        assert "<p" not in json.loads(line)["articleText"]


def test_handle_is_idempotent(bucket: Path) -> None:
    """Check that a repeated event gives the same files."""
    name = f"raw/blogs/{UPLOAD_DATE}/_READY"
    first = {output: (bucket / output).read_text() for output in run(bucket, name)}
    second = {output: (bucket / output).read_text() for output in run(bucket, name)}

    assert first == second


@pytest.mark.parametrize(
    ("name", "age"),
    [
        (f"raw/articles/{UPLOAD_DATE}/articles.json", timedelta(0)),
        (f"raw/articles/{UPLOAD_DATE}/_READY", timedelta(minutes=16)),
    ],
)
def test_handle_ignores_other_and_old_events(
    bucket: Path, name: str, age: timedelta
) -> None:
    """Check that a data file event and an old marker write nothing."""
    assert run(bucket, name, age) == []
    assert not (bucket / "processed").exists()


def test_handle_rejects_an_unknown_group(bucket: Path) -> None:
    """Check that a marker in an unknown folder fails loudly."""
    with pytest.raises(ValueError, match="unknown group"):
        run(bucket, f"raw/videos/{UPLOAD_DATE}/_READY")


def test_handle_fails_on_a_missing_file(bucket: Path) -> None:
    """Check that a group with a missing file fails instead of shrinking."""
    (bucket / f"raw/blogs/{UPLOAD_DATE}/members.json").unlink()

    with pytest.raises(FileNotFoundError):
        run(bucket, f"raw/blogs/{UPLOAD_DATE}/_READY")


class FakeJob:
    """A finished BigQuery job."""

    def __init__(self, rows: list[dict[str, Any]], output_rows: int = 0) -> None:
        self.rows = rows
        self.output_rows = output_rows

    def result(self) -> list[dict[str, Any]]:
        """Return the rows of a query; empty for a load."""
        return self.rows


class FakeBigQuery:
    """A BigQuery client that records the loads and returns set check rows."""

    project = PROJECT

    def __init__(self, root: Path) -> None:
        self.root = root
        self.loads: list[str] = []
        self.check_rows: list[dict[str, Any]] = []
        self.default_dataset = None

    def load_table_from_uri(self, uri: str, table: str, job_config: Any) -> FakeJob:
        """Record the load; its row count is the file's line count."""
        assert job_config is main.LOAD_CONFIG
        lines = (self.root / uri.removeprefix(f"gs://{BUCKET_NAME}/")).read_text()
        self.loads.append(table)
        return FakeJob([], len(lines.splitlines()))

    def query(self, query: str, job_config: Any) -> FakeJob:
        """Record the default dataset; return the set check rows."""
        assert query == main.DATA_CHECKS.read_text()
        self.default_dataset = job_config.default_dataset
        return FakeJob(self.check_rows)


@pytest.fixture
def bq(bucket: Path, monkeypatch: pytest.MonkeyPatch) -> FakeBigQuery:
    """
    Return the fake BigQuery client, with both clients and the settings in place.

    Parameters
    ----------
    bucket
        The folder that stands in for the bucket.
    monkeypatch
        Replaces the clients and sets the environment variables.

    Returns
    -------
    FakeBigQuery
        The client `handle_event` uses.
    """
    client = FakeBigQuery(bucket)
    monkeypatch.setenv("BQ_LOCATION", "europe-west1")
    monkeypatch.setenv("STAGING_DATASET", STAGING_DATASET)
    monkeypatch.setattr(main.storage, "Client", lambda: FakeClient(bucket))
    monkeypatch.setattr(main.bigquery, "Client", lambda location: client)
    return client


def log_lines(capsys: pytest.CaptureFixture[str], severity: str) -> list[str]:
    """
    Return the messages of the printed log lines of one severity.

    Parameters
    ----------
    capsys
        The captured output.
    severity
        The log level to keep.

    Returns
    -------
    list[str]
        The messages, in order.
    """
    lines = [json.loads(line) for line in capsys.readouterr().out.splitlines()]
    return [line["message"] for line in lines if line["severity"] == severity]


def storage_event(name: str, age: timedelta = timedelta(0)) -> CloudEvent:
    """
    Return a finalized event as Eventarc sends it, with the time ending in `Z`.

    Parameters
    ----------
    name
        The object name.
    age
        How long ago the event was sent.

    Returns
    -------
    CloudEvent
        The event for the dummy bucket.
    """
    sent = (datetime.now(UTC) - age).strftime("%Y-%m-%dT%H:%M:%S.%fZ")
    attributes = {
        "type": "google.cloud.storage.object.v1.finalized",
        "source": f"//storage.googleapis.com/projects/_/buckets/{BUCKET_NAME}",
        "time": sent,
    }
    return CloudEvent(attributes, {"bucket": BUCKET_NAME, "name": name})


def test_handle_event_cleans_and_loads_the_group(
    bucket: Path, bq: FakeBigQuery, capsys: pytest.CaptureFixture[str]
) -> None:
    """Check that a marker event writes the group's NDJSON and loads each file."""
    main.handle_event(storage_event(f"raw/articles/{UPLOAD_DATE}/_READY"))

    files = main.GROUPS["articles"]
    for file_name in files:
        raw = f"raw/articles/{UPLOAD_DATE}/{file_name}"
        assert (bucket / main.processed_name(raw)).is_file()
    assert bq.loads == [
        f"{PROJECT}.{STAGING_DATASET}.{file_name.removesuffix('.json')}"
        for file_name in files
    ]
    assert bq.default_dataset is not None
    assert bq.default_dataset.dataset_id == STAGING_DATASET
    assert len(log_lines(capsys, "INFO")) == len(files)


def test_handle_event_reads_the_event_time(bucket: Path, bq: FakeBigQuery) -> None:
    """Check that the event's own time, not the arrival, decides the age."""
    main.handle_event(
        storage_event(f"raw/articles/{UPLOAD_DATE}/_READY", timedelta(minutes=16))
    )

    assert not (bucket / "processed").exists()
    assert bq.loads == []


def test_handle_event_logs_an_error_per_failed_check_of_the_group(
    bq: FakeBigQuery, capsys: pytest.CaptureFixture[str]
) -> None:
    """Check that only the loaded group's failures become ERROR logs."""
    bq.check_rows = [
        {
            "check_name": "orphan_references",
            "table_name": "articles.category",
            "failures": 2,
        },
        {
            "check_name": "empty_table",
            "table_name": "article_categories",
            "failures": 0,
        },
        {"check_name": "empty_table", "table_name": "blog_posts", "failures": 1},
    ]

    main.handle_event(storage_event(f"raw/articles/{UPLOAD_DATE}/_READY"))

    assert log_lines(capsys, "ERROR") == [
        "data check orphan_references failed on articles.category: 2 failures"
    ]
