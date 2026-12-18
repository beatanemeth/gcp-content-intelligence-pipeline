import re

from bs4 import BeautifulSoup

# The Wix field that holds an article's HTML body.
HTML_FIELD = "articleText"
DROPPED_TAGS = ("script", "style")
BLANK_LINES = re.compile(r"\n\s*\n")


def clean_html(html: str) -> str:
    """
    Return the plain text of an HTML body, with blank lines between paragraphs.

    Parameters
    ----------
    html
        The HTML body of one article.

    Returns
    -------
    str
        The text, as the local cleaning produced it, so the results can be compared.
    """
    soup = BeautifulSoup(html, "html.parser")
    for tag in soup(DROPPED_TAGS):
        tag.decompose()
    text = soup.get_text("\n").replace("\xa0", " ")
    return BLANK_LINES.sub("\n\n", text).strip()


def clean(records: list[dict]) -> list[dict]:
    """
    Return the article records with their HTML body turned into plain text.

    Parameters
    ----------
    records
        The unwrapped records of `articles.json`.

    Returns
    -------
    list[dict]
        New records; a record without an HTML body is kept unchanged.
    """
    return [
        {**record, HTML_FIELD: clean_html(record[HTML_FIELD])}
        if isinstance(record.get(HTML_FIELD), str)
        else record
        for record in records
    ]
