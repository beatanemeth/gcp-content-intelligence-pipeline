import json
from pathlib import Path

import articles

DATA = Path(__file__).parents[2] / "data"


def test_clean_html_matches_the_local_output() -> None:
    """Check every dummy article against the output of the local cleaning."""
    raw = json.loads((DATA / "dummy_raw/articles/articles.json").read_text())["items"]
    cleaned = json.loads((DATA / "dummy_cleaned/articles.json").read_text())
    expected = {record["id"]: record["contentText"] for record in cleaned}

    for record in raw:
        assert articles.clean_html(record["articleText"]) == expected[record["_id"]]


def test_clean_html_drops_scripts_and_keeps_paragraphs() -> None:
    """Check that scripts, styles and `\xa0` go and paragraphs stay apart."""
    # Wix puts a line break between the paragraphs; the blank paragraph adds more.
    html = (
        "<style>p {}</style>\n<p>One\xa0two</p>\n<p><br></p>\n"
        "<script>x()</script>\n<p>Three</p>"
    )

    assert articles.clean_html(html) == "One two\n\nThree"


def test_clean_keeps_a_record_without_html() -> None:
    """Check that a record without a text body passes unchanged."""
    records = [{"_id": "a", "articleText": None}, {"_id": "b"}]

    assert articles.clean(records) == records
