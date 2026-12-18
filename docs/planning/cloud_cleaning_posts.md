# Brainstorming: cleaning the blog posts in the cloud

<br>

## Context

- **Goal:** turn the raw blog post structure ([data/dummy_raw/blogs/](../../data/dummy_raw/blogs/)) into the cleaned structure ([data/dummy_cleaned/blog_posts.json](../../data/dummy_cleaned/blog_posts.json)).
- **Method:** follow the 2 steps of the local cleaning (see [local_cleaning_data.md](local_cleaning_data.md#blog-posts-raw-to-temp-to-processed-two-steps)).
- **Group:** the cleaning needs 4 files: `blog_posts.json`, `blog_tags.json`, `blog_categories.json` and `members.json`.

<br>

## Steps in the cloud

| #   | Step                                                                                                                      | From the local cleaning                                  |
| --- | ------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------- |
| 1   | **Wait for the group:** all 4 files have landed, then `_READY`                                                            | Same marker as for articles                              |
| 2   | **Read:** posts, tags and categories are plain arrays; members are an object with records under `_items`                  | No unwrap except for members                             |
| 3   | **Rename and select:** `_id` becomes `id`; keep `title`, `excerpt`, `contentText`, `url`                                  | Same fields                                              |
| 4   | **Fix types:** category IDs are always a list; `firstPublishedDate` becomes the `YYYY-MM-DD` date in `Europe/Budapest`    | Same rules, except the date: locally it was the UTC date |
| 5   | **Reshape `metrics`:** keep only `likes` and `views`, default 0                                                           | Same rule                                                |
| 6   | **Look up tags and categories:** ID lists become label lists; `tagIds` becomes `tags`, `categoryIds` becomes `categories` | A join with 2 files                                      |
| 7   | **Look up authors:** `memberId` joins the member `_id`; `profile.nickname` fills `author`; `memberId` is dropped          | A join with the members file; was the second notebook    |
| 8   | **Write the result:** `processed/blogs/<upload-date>/blog_posts.ndjson`                                                   | NDJSON, overwritten on a repeat run                      |

- **No HTML cleaning:** `contentText` is already plain text.
- **Nested values:** `tags` and `categories` become repeated `STRING` columns; `metrics` becomes a `STRUCT` column with `likes` and `views`.

<br>

## Decision 1: one function or two?

**Problem:** articles and blog posts need different cleaning. They could share one function or have one each.

| Option           | How it works                                                                                | Weakness                                                                                                                                             |
| ---------------- | ------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------- |
| Two functions    | One per data type, each with its own trigger                                                | The trigger filters by bucket only, so **both** functions receive **every** event and each ignores half of them. Twice the deployments, IAM and logs |
| **One function** | One trigger; on `_READY`, the folder (`raw/articles/` or `raw/blogs/`) selects the cleaning | One function grows with each data type                                                                                                               |

**Recommendation:** **one function**.

- **Routing by folder:** the marker's path says which group is complete and which cleaning applies.
- **Shared parts written once:** the marker check, reading from Cloud Storage and writing NDJSON.
- **Separate parts kept apart:** one cleaning module per data type inside the function's code.

<br>

## Decision 2: keep the temp file?

**Problem:** locally, blog posts went through a temp file (`data_temp/blog_posts_1_intermediate.json`) between 2 notebooks.

**Recommendation:** **no temp file**.

- **Why the temp file existed:** the work was split across 2 notebooks, and a file was the only way to hand data from one to the other.
- **Replay still works:** the raw files stay unchanged in Cloud Storage, so a run can be repeated from the start.

<br>

## Decision 3: unknown IDs

**Problem:** the local rules differ. An unknown article category becomes `Uncategorized`; an unknown blog tag or category ID is kept as it is. An unknown member gives an empty `author`.

**Recommendation:** **keep the local rules**.

- **Why keep them:** the output then matches the local project, so the results can be compared.

<br>

## Decisions (confirmed)

- **One function**, routing by folder.
- **No temp file.**
- **Unknown IDs:** keep the local rules.
