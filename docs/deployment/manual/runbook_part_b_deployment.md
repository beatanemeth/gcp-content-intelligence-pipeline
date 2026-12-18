# Runbook: manual deployment (plain)

> The commands of one run, in order: deploy the pipeline (Part B) to `dev`, run it on the data, check the result and remove it again. The commands change a real GCP project; run them by hand. Part A must exist first: [platform set-up](runbook_part_a_platform_setup.md).
>
> **Runbooks, in order:** [platform set-up](runbook_part_a_platform_setup.md), then manual deployment (this runbook) or its [recorded version](runbook_part_b_deployment_recorded.md). The deployment from GitHub Actions has its own runbooks in [github_actions/](../github_actions/).

| Part                                               | When                        | Cost                                 |
| -------------------------------------------------- | --------------------------- | ------------------------------------ |
| [Before you start](#before-you-start)              | Every run                   | None                                 |
| [1. Before the first run](#1-before-the-first-run) | Once per laptop and project | None                                 |
| [2. Deploy](#2-deploy)                             | Every run                   | Within the free tier, or a few cents |
| [3. Run the pipeline](#3-run-the-pipeline)         | Every run                   | Within the free tier                 |
| [4. Check the data](#4-check-the-data)             | Every run                   | Within the BigQuery free tier        |
| [5. Remove everything](#5-remove-everything)       | At the end of every run     | Stops the cost                       |

<br>

## Before you start

- **Folder:** every command runs in a terminal on your laptop, in the **repository root**. `terraform -chdir=terraform/envs/dev` runs Terraform in the environment folder.
- **Tools:** the [Google Cloud CLI](https://docs.cloud.google.com/sdk/docs/install), which holds `gcloud` and `bq`, and [Terraform](https://developer.hashicorp.com/terraform/install) 1.16 or later, as `terraform/envs/dev/versions.tf` requires. Check them with `gcloud --version`, `bq version` and `terraform version`.
- **Your values in capitals:** a word such as `YOUR_PROJECT_ID` stands for your own value. Replace the whole word, and type no `<` or `>`: bash reads them as redirections.

**Set the project ID once:** at the start of every run. Find the ID in the `PROJECT_ID` column of the list, then store it in a shell variable:

```bash
gcloud auth login              # the list below needs it
gcloud projects list
PROJECT_ID=YOUR_PROJECT_ID
echo "$PROJECT_ID"
```

Expected: your project ID. The variable lives only in this terminal; in a new terminal, set it again.

<br>

## 1. Before the first run

Skip a step that is already done; each one is safe to run again.

### 1.1 Log in twice

`gcloud` and `bq` use the first login; Terraform uses the second one (Application Default Credentials).

```bash
gcloud auth login
gcloud auth application-default login
```

If both logins ran for an earlier run, check them instead:

```bash
gcloud auth list
gcloud auth application-default print-access-token > /dev/null && echo "ADC ok"
```

Expected: your account with a `*` (active), then `ADC ok`. If either one fails, run that login again.

### 1.2 Part A request: the Monitoring API

The error alert needs `monitoring.googleapis.com`. Check first; Google enables it by default in new projects:

```bash
gcloud services list --enabled --project="$PROJECT_ID" | grep monitoring
```

Expected: one line, `monitoring.googleapis.com` and its title. If nothing prints, enable it, then check again:

```bash
gcloud services enable monitoring.googleapis.com --project="$PROJECT_ID"
```

### 1.3 Local values

Copy the two `.example` files and replace the placeholders. Both copies are git-ignored. `-n` never overwrites a copy that already exists.

```bash
cp -n terraform/envs/dev/terraform.tfvars.example terraform/envs/dev/terraform.tfvars
cp -n terraform/envs/dev/backend.hcl.example terraform/envs/dev/backend.hcl
```

| File               | Holds                                                                | Read by                      |
| ------------------ | -------------------------------------------------------------------- | ---------------------------- |
| `terraform.tfvars` | `alert_email`, `article_author`, `article_base_url` and `project_id` | `terraform plan` and `apply` |
| `backend.hcl`      | `bucket = "YOUR_PROJECT_ID-tfstate"`, Part A's state bucket          | `terraform init`             |

### 1.4 Connect Terraform to the state bucket

```bash
terraform -chdir=terraform/envs/dev init -backend-config=backend.hcl
```

Expected: `Terraform has been successfully initialized!` A first run also prints `Successfully configured the backend "gcs"!`.

If it fails with `Backend configuration changed`, `backend.hcl` differs from the last `init`; usually it still holds the placeholder. Put the real bucket back and run `init` again.

### 1.5 The data

The repository holds only the dummy data, in `data/dummy_raw/`. A real export is not part of the repository. To run the pipeline on one, copy its files on your laptop into the local folder `data/raw/`, with the same folders and file names. Git ignores this folder, so the export is never committed; step 3.1 uploads it to the cloud. Skip this step to run on the dummy data.

```bash
ls data/raw/articles data/raw/blogs
```

Expected: the same file names as in `data/dummy_raw/`: `article_categories.json` and `articles.json`, then `blog_categories.json`, `blog_posts.json`, `blog_tags.json` and `members.json`.

<br>

## 2. Deploy

### 2.1 Plan

```bash
terraform -chdir=terraform/envs/dev plan -out=dev.tfplan
```

Expected: `Plan: 37 to add, 0 to change, 0 to destroy.` Any `destroy` or a different number: stop and check. The plan file is git-ignored.

### 2.2 Apply

```bash
terraform -chdir=terraform/envs/dev apply dev.tfplan
```

Expected: `Apply complete! Resources: 37 added, 0 changed, 0 destroyed.`, then the output `data_bucket_name`.

**Wait about 2 minutes** before part 3: a new trigger can take that long to receive events, and a file uploaded before then starts nothing.

**Console:** Ctrl+click a printed link to open it.

```bash
echo "https://console.cloud.google.com/functions/list?project=$PROJECT_ID"
echo "https://console.cloud.google.com/bigquery?project=$PROJECT_ID"
```

Expected: the function `content-pipeline-dev-processor`; the datasets `content_pipeline_dev_staging`, `content_pipeline_dev_cleaned` and `content_pipeline_dev_analysis`.

<br>

## 3. Run the pipeline

### 3.1 Upload the data

The dummy data:

```bash
scripts/upload_data.sh
```

Or a real export, from step 1.5:

```bash
scripts/upload_data.sh data/raw
```

Expected: one line per group, with the bucket name and today's date (UTC):

```text
Uploaded articles to gs://content-pipeline-dev-data-.../raw/articles/YYYY-MM-DD/
Uploaded blogs to gs://content-pipeline-dev-data-.../raw/blogs/YYYY-MM-DD/
```

### 3.2 The function's logs

Wait a minute for the function to finish, then read its logs:

```bash
gcloud logging read 'resource.type="cloud_run_revision" AND resource.labels.service_name="content-pipeline-dev-processor" AND (log_id("run.googleapis.com/stdout") OR log_id("run.googleapis.com/stderr"))' \
  --project="$PROJECT_ID" --freshness=1h --limit=50 --format="value(timestamp, severity, textPayload)"
```

Expected: 6 `INFO` lines, one per file, `<file>: <n> rows loaded into <table>`, and no `WARNING` or `ERROR`. A file can appear twice: Eventarc delivers an event at least once, and the second load replaces the rows of the first.

- **No lines:** wait a minute and read again. Still none: the trigger was not ready yet; upload again (step 3.1), with the same data. The upload overwrites the same day's files, and the loads replace the rows.
- **`WARNING ... dropped as too old`:** the event arrived more than 15 minutes after the upload. Upload again.
- **`ERROR data check ... failed`:** the load worked, but the data breaks a check; step 4.1 shows which one. An `ERROR` also sends an email to `alert_email`.
- **`ERROR` with a traceback:** BigQuery rejected a file, often a field that does not match the staging schema. Fix the file, then upload again.

<br>

## 4. Check the data

### 4.1 The data checks

```bash
bq query --project_id="$PROJECT_ID" --use_legacy_sql=false --location=europe-west1 \
  --dataset_id="$PROJECT_ID:content_pipeline_dev_staging" < function/data_checks.sql
```

Expected: one row per check and table, with `0` in every `failures` cell.

### 4.2 Every view returns rows

```bash
for view in content_pipeline_dev_cleaned.{articles,blog_posts,content} \
            content_pipeline_dev_analysis.{content_per_month,tag_frequency,top_posts_per_category,article_text_stats,engagement_by_category,blog_post_view_velocity}; do
  bq query --project_id="$PROJECT_ID" --use_legacy_sql=false --location=europe-west1 --format=csv \
    "SELECT '$view' AS view, COUNT(*) AS row_count FROM $view"
done
```

Expected: 9 results, each with a `row_count` above 0.

If a view fails, its SQL has an error. Fix the view's template in `terraform/modules/content_pipeline/templates/`, then run steps 2.1 and 2.2 again; only the view changes.

### 4.3 Look at the results (optional)

In the terminal, for example the tag frequency:

```bash
bq query --project_id="$PROJECT_ID" --use_legacy_sql=false --location=europe-west1 \
  "SELECT content_type, tag, uses FROM content_pipeline_dev_analysis.tag_frequency ORDER BY uses DESC, tag LIMIT 20"
```

Or in the Console: open the link, then a view under `content_pipeline_dev_analysis`, then **Query**.

```bash
echo "https://console.cloud.google.com/bigquery?project=$PROJECT_ID"
```

Keep what you need before part 5: `destroy` removes the data with the resources.

<br>

## 5. Remove everything

### 5.1 Destroy every resource of the pipeline

Answer `yes` when the plan shows `37 to destroy`. Part A stays.

```bash
terraform -chdir=terraform/envs/dev destroy
```

Expected: `Destroy complete! Resources: 37 destroyed.`

If it stops with an error, run it again: a resource that depends on another one is sometimes removed only on the second run.

### 5.2 Nothing left in the state

```bash
terraform -chdir=terraform/envs/dev state list
```

Expected: no output. The next run starts again at part 2. To remove Part A as well, see [platform set-up](runbook_part_a_platform_setup.md#4-remove-part-a).
