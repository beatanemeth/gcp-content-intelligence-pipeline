# Brainstorming: cleaning the articles in the cloud

<br>

## Context

- **Starting point:** the raw files are in Cloud Storage; the first look in Cloud Shell is done.
- **Goal:** turn the raw article structure ([data/dummy_raw/articles/](../../data/dummy_raw/articles/)) into the cleaned structure ([data/dummy_cleaned/articles.json](../../data/dummy_cleaned/articles.json)).
- **Method:** follow the steps of the local cleaning (see [local_cleaning_data.md](local_cleaning_data.md#articles-raw-to-processed-one-step)).
- **Group:** the cleaning needs 2 files: `articles.json` and `article_categories.json`.

<br>

## Steps in the cloud

| #   | Step                                                                                                      | From the local cleaning                                  |
| --- | --------------------------------------------------------------------------------------------------------- | -------------------------------------------------------- |
| 1   | **Wait for the group:** both files have landed                                                            | The category lookup needs both files                     |
| 2   | **Read and unwrap:** take the records under `items` in both files                                         | Both files are objects, not arrays                       |
| 3   | **Rename and select** the 9 fields                                                                        | `_id` becomes `id`, `lead` becomes `excerpt`, and so on  |
| 4   | **Fix types:** `tags` is always a list; `_createdDate` becomes the `YYYY-MM-DD` date in `Europe/Budapest` | Same rules, except the date: locally it was the UTC date |
| 5   | **Derive fields:** `url` from a base URL plus `articleLink`; `author` as a fixed name                     | Both values become **configuration**, not code           |
| 6   | **Clean HTML** in `contentText`                                                                           | BeautifulSoup                                            |
| 7   | **Look up categories:** the ID becomes a title, or `Uncategorized`                                        | A join with the second file                              |
| 8   | **Write the result** to a `processed` area in Cloud Storage                                               | Raw stays unchanged; the output can be rebuilt           |

<br>

## Service: Cloud Run functions, started by Eventarc

- **Python:** step 6 needs an HTML parser. In BigQuery SQL it would mean fragile regular expressions; in Python it is BeautifulSoup, the existing code.
- **Event-driven:** starts when a file lands; no cost while idle.
- **Right size:** 2 small files, seconds of work. Dataflow and Dataproc are far too big.

<br>

## Decision 1: when is the group complete?

**Problem:** every file that lands sends its own event. With 2 files, the function starts twice. It must clean once, and only when both files are present.

| Option                         | How it works                                                                                                                       | Weakness                                                          |
| ------------------------------ | ---------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------- |
| Trigger on one file only       | Act on `articles.json`; assume the category file is already there                                                                  | Depends on the upload order; breaks silently if the order changes |
| Check on every event           | Each run checks whether both files exist                                                                                           | Both runs can see both files and clean twice                      |
| **Marker file, uploaded last** | The laptop uploads the data files, then an empty `_READY` file. The function acts only on `_READY`; every other event ends at once | One extra file per upload                                         |

**Recommendation:** the **marker file**.

- **Group = folder:** each upload goes to its own folder, for example `raw/articles/<upload-date>/`. The marker says "this folder is complete".
- **Marker in a separate command:** a multi-file copy can upload files in parallel, in any order. Uploading the marker after the copy has finished guarantees it lands last.
- **Filtering in the function:** an Eventarc trigger on Cloud Storage filters by bucket, not by file name. So the function receives every event and checks the name itself.
- **Safe to repeat:** Eventarc can deliver an event more than once, and a failed run is retried. The output has a fixed name and is overwritten, so a second run gives the same result (the run is **idempotent**).

<br>

## Decision 2: the output layout

**Problem:** the local output is a JSON **array**. BigQuery does not load that layout.

- **BigQuery loads newline-delimited JSON (NDJSON):** one complete record per line, with no surrounding array and no commas between records.
- **Nested values are fine:** `tags` (a list) becomes a repeated `STRING` column.
- **Output file:** for example `processed/articles/<upload-date>/articles.ndjson`, one article per line.

<br>

## Decisions

- **Group complete:** a `_READY` marker, uploaded last, in its own command.
- **Output layout:** NDJSON in `processed/`, one file per raw file, overwritten on a repeat run.
