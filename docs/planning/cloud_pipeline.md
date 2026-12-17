# Brainstorming: the data pipeline

<br>

## Data types

| Group (`<group>`) | Group files                                                                 | Cleaning                                                                   | Reasoning                                                |
| ----------------- | --------------------------------------------------------------------------- | -------------------------------------------------------------------------- | -------------------------------------------------------- |
| `articles`        | `articles.json`, `article_categories.json`                                  | Unwrap, rename, fix types, derive fields, clean HTML, look up categories   | [cloud_cleaning_articles.md](cloud_cleaning_articles.md) |
| `blogs`           | `blog_posts.json`, `blog_tags.json`, `blog_categories.json`, `members.json` | Rename, fix types, reshape `metrics`, look up tags, categories and authors | [cloud_cleaning_posts.md](cloud_cleaning_posts.md)       |

The dummy group files are in [data/dummy_raw/articles/](../../data/dummy_raw/articles/) and [data/dummy_raw/blogs/](../../data/dummy_raw/blogs/).

<br>

## Starting steps

- **Laptop:** pushes the raw JSON files of a group to their own folder (`raw/<group>/<upload-date>/`), then a `_READY` marker in a separate command.
- **Cloud Storage:** stores the raw files unchanged: the landing zone.
- **Cloud Shell:** the first look at the data, before the cleaning is designed.

<br>

## The rule after the first look

For each cleaning step, one question: **does it block the load, or is it something SQL cannot do well?**

- **Yes:** Python, in the function. Keep this to a minimum.
- **No:** SQL, in a BigQuery view.

| Cleaning step                        | Blocks the load, or SQL cannot do it well?                          | Where                                                                                               |
| ------------------------------------ | ------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------- |
| Unwrap `items` and `_items`          | Yes: BigQuery cannot load the wrapper object                        | **Python**                                                                                          |
| Write NDJSON                         | Yes: the only JSON layout BigQuery loads                            | **Python**                                                                                          |
| Clean HTML, keeping paragraph breaks | Yes: SQL has no HTML parser; regular expressions break on real HTML | **Python**                                                                                          |
| Rename and select fields             | No                                                                  | SQL: cleaned view                                                                                   |
| Fix types (dates, lists)             | No                                                                  | SQL: cleaned view; staging keeps the full `TIMESTAMP`, the view takes its date in `Europe/Budapest` |
| Derive `url` and `author`            | No                                                                  | SQL: cleaned view; the values as configuration                                                      |
| Reshape `metrics`                    | No                                                                  | SQL: cleaned view                                                                                   |
| Look up categories, tags and members | No                                                                  | SQL: cleaned view (joins)                                                                           |
| Unknown IDs                          | No                                                                  | SQL: the cleaned view applies the rule; the data checks count them                                  |

<br>

## The pipeline

| #   | Step                                                                                                          | Element                                                                 |
| --- | ------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------- |
| 1   | Upload the group's files, then `_READY`                                                                       | Laptop, to `raw/<group>/<upload-date>/`                                 |
| 2   | Keep every upload; move old ones to a colder storage class                                                    | Cloud Storage with a lifecycle rule                                     |
| 3   | Send an event for every file                                                                                  | Eventarc                                                                |
| 4   | On `_READY`, for each file on its own: unwrap, clean HTML, write NDJSON to `processed/<group>/<upload-date>/` | Cloud Run function (Python)                                             |
| 5   | Load each file 1:1, replacing its table                                                                       | `content_staging`: 6 tables, Wix field names, strict schemas            |
| 6   | Run the data checks; log an `ERROR` on failure                                                                | The function, after the loads; a Cloud Monitoring alert on `ERROR` logs |
| 7   | Rename, fix types, derive fields, look up names                                                               | `content_cleaned`: `articles`, `blog_posts`, `content` views            |
| 8   | Answer the questions                                                                                          | `content_analysis`: 6 views                                             |
| 9   | Charts                                                                                                        | Looker Studio                                                           |

- **Pipeline boundaries:** steps 1 to 6. Steps 7 and 8 are views, current after every load. Step 9 reads them.
- **Staging holds the newest full export;** `raw/` and `processed/` keep every upload by date.

---

### BigQuery layers

| Dataset            | Holds                                        | Job                                                       |
| ------------------ | -------------------------------------------- | --------------------------------------------------------- |
| `content_staging`  | 6 tables, one per export file                | The data as delivered, after unwrapping and HTML cleaning |
| `content_cleaned`  | 3 views: `articles`, `blog_posts`, `content` | Renames, types, derived fields, lookups                   |
| `content_analysis` | 6 views                                      | One answer per question                                   |

---

### The 6 analysis views

| View                      | Question                                                                                   |
| ------------------------- | ------------------------------------------------------------------------------------------ |
| `content_per_month`       | How many items were published each month, per content type, and what is the running total? |
| `tag_frequency`           | Which tags are used most, per content type?                                                |
| `top_posts_per_category`  | Which 3 blog posts have the most views in each category, and who wrote them?               |
| `article_text_stats`      | How long are the articles on average, per category?                                        |
| `engagement_by_category`  | Which blog post categories turn views into likes best?                                     |
| `blog_post_view_velocity` | How many views per month does a blog post collect, on average, by publication year?        |

<br>

## Around the pipeline

- **IAM:** 3 service accounts (build, trigger, runtime); each role on the smallest scope.
- **Function limits:** at most 2 instances; internal ingress only.
- **Old events:** events older than 15 minutes are dropped, which ends days of retries.
