# Review of the local cleaning

<br>

## Context

- **Source:** the local project, [Wix Content Intelligence Pipeline](https://github.com/beatanemeth/wix-content-intelligence-pipeline/tree/main/ETL): its raw data and 3 notebooks in `ETL/`.
- **Scope:** articles and blog posts only.
- **Assumption to check:** each raw file can be cleaned on its own.

<br>

## Raw file layouts

| File                              | Layout                                                             |
| --------------------------------- | ------------------------------------------------------------------ |
| `wix_articles_data.json`          | Object; records under `items`                                      |
| `wix_articles-category_data.json` | Object; records under `items`                                      |
| `wix_blog_posts_data.json`        | Plain array                                                        |
| `wix_blog_tags_data.json`         | Plain array                                                        |
| `wix_blog_categories_data.json`   | Plain array                                                        |
| `wix_members_data.json`           | Object; records under `_items`; each record has a nested `profile` |

**Field names:** the current export uses `articleText`, `keywords` and `articleLink` instead of `articletext`, `arraystring` and `urlvege1` plus `urlvege`. Its dummy version is in [data/dummy_raw/](../../data/dummy_raw/).

<br>

## Articles: raw to processed, one step

Notebook: [`1_prepare_articles_data.ipynb`](https://github.com/beatanemeth/wix-content-intelligence-pipeline/blob/main/ETL/1_prepare_articles_data.ipynb). No temp file.

- **Input:** `wix_articles_data.json`, `wix_articles-category_data.json`.
- **Rename and select 9 fields:**
  - `_id` becomes `id`.
  - `lead` becomes `excerpt`.
  - `articletext` becomes `contentText`.
  - `category` becomes `categoryId`.
  - `arraystring` becomes `tags`.
- **Fix types:**
  - `tags` is forced to be a list; anything else becomes an empty list.
  - `_createdDate` becomes `publishedDate` as `YYYY-MM-DD`.
- **Derive fields:**
  - `url` is built from a fixed base URL plus `urlvege1` and `urlvege`.
  - `author` is a fixed name, the same for every article.
- **Clean HTML:** `contentText` goes through BeautifulSoup. It drops `script` and `style`, extracts the text, replaces non-breaking spaces, and collapses blank lines.
- **Look up categories:** the category ID becomes its title from the categories file, or `Uncategorized` if not found. The column is renamed to `category`.
- **Output:** `data_processed/articles.json`, a JSON array of records.

<br>

## Blog posts: raw to temp to processed, two steps

---

### Step 1: raw to temp

Notebook: [`2_1_prepare_blog_posts_data_intermediate.ipynb`](https://github.com/beatanemeth/wix-content-intelligence-pipeline/blob/main/ETL/2_1_prepare_blog_posts_data_intermediate.ipynb).

- **Input:** `wix_blog_posts_data.json`, `wix_blog_tags_data.json`, `wix_blog_categories_data.json`.
- **Rename and select:** `_id` becomes `id`. `title`, `excerpt`, `contentText`, `url`, `tagIds` and `memberId` are kept.
- **Fix types:**
  - Category IDs are forced to be a list.
  - `firstPublishedDate` becomes `publishedDate` as `YYYY-MM-DD`.
- **Reshape:** only `likes` and `views` are kept from `metrics`, defaulting to 0.
- **Look up tags and categories:** the ID lists become label lists from the tags and categories files. An unknown ID is kept as it is. `tagIds` becomes `tags`, and `categoryIds` becomes `categories`.
- **Placeholder:** `author` is left empty for now.
- **No HTML cleaning:** `contentText` is taken as it is.
- **Output:** `data_temp/blog_posts_1_intermediate.json`.

---

### Step 2: temp to processed

Notebook: [`2_2_prepare_blog_posts_data_authors.ipynb`](https://github.com/beatanemeth/wix-content-intelligence-pipeline/blob/main/ETL/2_2_prepare_blog_posts_data_authors.ipynb).

- **Input:** the temp file, `wix_members_data.json`.
- **Look up authors:** `memberId` is joined to the member's `_id`, which gives `profile.nickname`. That nickname fills `author`, and `memberId` is dropped.
- **Output:** `data_processed/blog_posts.json`, a JSON array of records.

<br>

## Finding

- **Both need lookups in other files:**
  - Articles need the categories file.
  - Blog posts need the tags, categories and members files.
- **Consequence:** the cleaning works on a **group of files** that arrive together, not on one file. This shapes the service decision.
