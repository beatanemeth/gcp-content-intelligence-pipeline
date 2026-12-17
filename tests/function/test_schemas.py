import json
from pathlib import Path

import main
import pytest

ROOT = Path(__file__).parents[2]
DUMMY_RAW = ROOT / "data/dummy_raw"
SCHEMAS = ROOT / "terraform/modules/content_pipeline/schemas"

# Each raw file with its group folder; the table and schema take the file's name.
FILES = [(group, name) for group, names in main.GROUPS.items() for name in names]


def schema_problems(record: dict, columns: list[dict], prefix: str = "") -> list[str]:
    """
    Return the unknown fields and the missing REQUIRED fields of one record.

    BigQuery fails a load on either, so the dummy data must have neither.

    Parameters
    ----------
    record
        One cleaned record, or a nested RECORD value.
    columns
        The schema columns at the same level.
    prefix
        The path of the nested record, for the messages.

    Returns
    -------
    list[str]
        One message per problem; empty if the record fits.
    """
    known = {column["name"] for column in columns}
    problems = [f"unknown field {prefix}{key}" for key in record if key not in known]

    for column in columns:
        name = column["name"]
        value = record.get(name)
        if value is None:
            if column.get("mode") == "REQUIRED":
                problems.append(f"missing REQUIRED field {prefix}{name}")
        elif column["type"] == "RECORD":
            problems += schema_problems(value, column["fields"], f"{prefix}{name}.")

    return problems


@pytest.mark.parametrize(("group", "file_name"), FILES)
def test_dummy_records_fit_their_schema(group: str, file_name: str) -> None:
    """Check every cleaned dummy record against its staging table's schema."""
    raw = (DUMMY_RAW / group / file_name).read_text(encoding="utf-8")
    schema = json.loads((SCHEMAS / file_name).read_text(encoding="utf-8"))

    ndjson = main.clean_file(file_name, raw)
    problems = {
        problem
        for line in ndjson.splitlines()
        for problem in schema_problems(json.loads(line), schema)
    }

    assert problems == set()


def test_schema_problems_finds_a_bad_record() -> None:
    """Check that the check itself reports both kinds of problem."""
    schema = json.loads((SCHEMAS / "members.json").read_text(encoding="utf-8"))
    record = {"status": "APPROVED", "profile": {"nickname": "Author 1", "age": 30}}

    assert schema_problems(record, schema) == [
        "missing REQUIRED field _id",
        "unknown field profile.age",
    ]
