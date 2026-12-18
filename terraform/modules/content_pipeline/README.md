# Module: content_pipeline

> Authorship note: see the root README.

Part B of the story: the content pipeline as a standalone Terraform module. It creates only what the pipeline uses and changes nothing in Part A.

**Purpose of this file:** the module's contract. What a caller must provide, what they get back, what the module creates and what it does not. The design reasoning is in the [plan](../../../docs/planning/); the code and its tests are the detail.

<br>

## What it needs from Part A

- **Project** with billing linked.
- **10 APIs enabled:** `storage`, `cloudfunctions`, `run`, `cloudbuild`, `artifactregistry`, `eventarc`, `pubsub`, `bigquery`, `iam`, `cloudresourcemanager`. The module enables none: a `destroy` could switch them off for every other feature.
- **Cloud Storage service agent** holds `roles/pubsub.publisher`.
- **Team B** holds `Owner` on the project.

`bootstrap/bootstrap.sh` creates all four in this repository.

<br>

## Inputs and outputs

| Name               | Kind   | Description                                                                         |
| ------------------ | ------ | ----------------------------------------------------------------------------------- |
| `project_id`       | Input  | ID of the GCP project that Part A provides                                          |
| `region`           | Input  | Region of every regional resource, such as `europe-west1`                           |
| `environment`      | Input  | 1 to 5 lowercase letters or digits, such as `dev`; part of every cloud name         |
| `alert_email`      | Input  | Receives the function's error alerts; sensitive                                     |
| `article_author`   | Input  | The author of every article; the export has no author field                         |
| `article_base_url` | Input  | The site's address, such as `https://example.com`, with no path or trailing slash   |
| `data_bucket_name` | Output | Name of the data bucket, with its random suffix; the upload script reads it         |

No defaults: a missing input stops `plan` at once. No provider block: the caller configures `google`.

<br>

## What it creates

| File            | Creates                                                                                     |
| --------------- | ------------------------------------------------------------------------------------------- |
| `storage.tf`    | Data bucket (old uploads move to NEARLINE after 30 days) and source bucket                  |
| `bigquery.tf`   | 3 datasets, 6 staging tables, 3 cleaned views, 6 analysis views                             |
| `iam.tf`        | 3 service accounts (build, trigger, runtime) and their project, bucket and dataset grants  |
| `function.tf`   | The code zip, the `processor` function, its Eventarc trigger and the trigger's invoker grant |
| `monitoring.tf` | An email channel and an alert on the function's `ERROR` logs                                |

- **Names:** every name starts with `content-pipeline-<environment>` (`content_pipeline_<environment>` for datasets); the buckets add a random suffix. A second copy needs another `environment`.
- **Function limits:** at most 2 instances, internal ingress only, a 300-second timeout.
- **`destroy` removes everything,** data included.
---

### Analysis views: the 6 questions

One view in the analysis dataset per question. Each SQL file opens with its question and the exact definition of its metric.

| View                                                                               | Question                                                                                   | SQL technique                 |
| ---------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------ | ----------------------------- |
| [`content_per_month`](templates/analysis/content_per_month.sql.tftpl)             | How many items were published each month, per content type, and what is the running total? | Running total (`SUM ... OVER`) |
| [`tag_frequency`](templates/analysis/tag_frequency.sql.tftpl)                     | Which tags are used most, per content type?                                                | `CROSS JOIN UNNEST`           |
| [`top_posts_per_category`](templates/analysis/top_posts_per_category.sql.tftpl)   | Which 3 blog posts have the most views in each category, and who wrote them?               | Ranking (`ROW_NUMBER`)        |
| [`article_text_stats`](templates/analysis/article_text_stats.sql.tftpl)           | How long are the articles on average, per category?                                        | Word count (`REGEXP_EXTRACT_ALL`) |
| [`engagement_by_category`](templates/analysis/engagement_by_category.sql.tftpl)   | Which blog post categories turn views into likes best?                                     | Ratio (`SAFE_DIVIDE`)         |
| [`blog_post_view_velocity`](templates/analysis/blog_post_view_velocity.sql.tftpl) | How many views per month does a blog post collect, on average, by publication year?        | Date arithmetic (`DATE_DIFF`) |

The questions come from [the plan](../../../docs/planning/cloud_pipeline.md#the-6-analysis-views).

---

### Service accounts and grants

One account per job, no keys. Each role on the smallest scope that works.

| Account | Role                            | Scope                     | Allows                              |
| ------- | ------------------------------- | ------------------------- | ----------------------------------- |
| runtime | `roles/storage.objectUser`      | Data bucket               | Read `raw/`, overwrite `processed/` |
| runtime | `roles/bigquery.dataEditor`     | Staging dataset           | Replace the staging tables' rows    |
| runtime | `roles/bigquery.jobUser`        | Project                   | Start load and query jobs           |
| trigger | `roles/eventarc.eventReceiver`  | Project                   | Receive events                      |
| trigger | `roles/run.invoker`             | The function's service    | Call the function                   |
| build   | `roles/artifactregistry.writer` | Project                   | Push the built image                |
| build   | `roles/logging.logWriter`       | Project                   | Write the build logs                |
| build   | `roles/storage.objectViewer`    | Project, with a condition | Read the source code only           |

- **The build condition:** Google copies the code into its own `gcf-v2-sources-...` bucket, which exists only after the first deploy. The condition allows only that prefix and the source bucket.
- **The 2-minute wait:** a `time_sleep` holds the function's build until the project grants take effect.
- **`*_iam_member` only:** a `*_iam_binding` or `*_iam_policy` would remove access that Team A or another feature has granted.

<br>

## Usage

```hcl
module "content_pipeline" {
  source = "../../modules/content_pipeline"

  alert_email      = var.alert_email
  article_author   = var.article_author
  article_base_url = var.article_base_url
  environment      = "dev"
  project_id       = var.project_id
  region           = var.region
}
```

The `dev` root module (`terraform/envs/dev/`) makes this call.

<br>

## Test

The files in `tests/` run the module against a mocked `google` provider; nothing reaches GCP. The `archive` provider is real: it zips the code on the laptop.

```bash
cd terraform/modules/content_pipeline
terraform init -backend=false
terraform test   # expected: 20 passed, 0 failed
```
