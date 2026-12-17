# Content intelligence platform: planning data pipeline with GCP deployment

This folder plans a new portfolio project. It takes an earlier local project ([Wix Content Intelligence Pipeline](https://github.com/beatanemeth/Wix-Content-Intelligence-Pipeline)) and redesigns it as a cloud data pipeline on **Google Cloud**, built with **Terraform**.

> **Authorship note:** Plan and decisions are mine. Claude Code helped with research and wording.

<br>

## Files order

1. [Background](project_background.md)
2. [Review of the local cleaning](local_cleaning_data.md)
3. [Brainstorming: cleaning the articles in the cloud](cloud_cleaning_articles.md)
4. [Brainstorming: cleaning the blog posts in the cloud](cloud_cleaning_posts.md)
5. [Brainstorming: the data pipeline](cloud_pipeline.md)
6. [Story overview: cloud setup](cloud_story.md)

<br>

## Steps

Each step is one branch and one pull request. Steps 1 to 5 are proven offline; the GCP check of steps 3 to 5 is a `terraform plan` (it reads the project but creates nothing). Step 6 is the first `apply`, because one apply costs least; the trade-off is that an SQL error in step 5 shows only in step 6.

| #   | Step                            | Adds                                                                                          |
| --- | ------------------------------- | --------------------------------------------------------------------------------------------- |
| 1   | Tooling and Part A stand-in     | Python and Terraform check settings, `bootstrap/bootstrap.sh`                                 |
| 2   | Python cleaning                 | Unwrap, clean HTML, write NDJSON; the `_READY` filter; the 15-minute limit                    |
| 3   | Terraform foundation            | The environment, the module, 2 buckets, 3 datasets, 6 staging tables, 3 service accounts      |
| 4   | Function, trigger and alert     | The Cloud Run function, the Eventarc trigger, the loads, the upload script, the error alert   |
| 5   | Cleaned and analysis views      | `content_cleaned` (3 views) and `content_analysis` (6 views)                                  |
| 6   | Deployment                      | One cycle on GCP (apply, run, destroy), by hand or from a GitHub Actions workflow             |

Looker Studio is optional and needs no branch: its screenshots go into the README after step 6.

---

### Step 1: tooling and Part A stand-in

- **Goal:** every later step can run its checks on the laptop; the 6 elements of Part A exist, so Part B has a project to plan against.
- **Files:** `pyproject.toml` (Ruff, Pyright, pytest), `.tflint.hcl`; `bootstrap/bootstrap.sh`, taken over from the earlier build with one fix: the service agent's email is trimmed before the role grant.
- **Offline check:** each tool runs and passes on the empty project; ShellCheck and `bash -n` on the script.
- **GCP check:** the maintainer runs the script once; the project, the budget, the state bucket, the APIs and the agent's role exist.

### Step 2: Python cleaning

- **Goal:** the function's code, without the cloud. It acts only on `_READY`, routes by folder (`raw/articles/` or `raw/blogs/`), unwraps `items` and `_items`, cleans the HTML of `contentText` and writes one NDJSON file per raw file. It drops an event older than 15 minutes.
- **Files:** `function/main.py`, one cleaning module per group, `function/requirements.txt`, `tests/function/`; `.github/workflows/checks.yml` with the Python and shell jobs.
- **Offline check:** pytest on `data/dummy_raw/`; Ruff and Pyright; the workflow runs on the pull request.
- **GCP check:** none.

### Step 3: Terraform foundation

- **Goal:** the environment `terraform/envs/dev/` calls the module `terraform/modules/content_pipeline/`, with the state in the state bucket under the prefix `content-pipeline`. The module holds every resource the function needs.
- **Commits, one per concern:**
  - **Skeleton and storage:** the environment and module files; `storage.tf` with the data bucket (`raw/` and `processed/`, the lifecycle rule to a colder storage class) and the function source bucket.
  - **BigQuery staging:** `bigquery.tf` with the 3 datasets and the 6 staging tables, one per export file, with the Wix field names and strict schemas (`schemas/<table>.json`); `scripts/data_checks.sql`.
  - **Service accounts and IAM:** `iam.tf`. The build account reads the source bucket; the trigger account invokes the function; the runtime account reads and writes the data bucket, loads into `content_staging` and runs BigQuery jobs.
- **Offline check:** `terraform fmt`, `validate`, `tflint`; `terraform test` per concern (names, public access prevention, the lifecycle rule, the table schemas, the exact set of grants); pytest checks that each dummy NDJSON record matches its schema; the Terraform job joins the workflow.
- **GCP check:** `terraform init -backend-config=backend.hcl`, then `terraform plan`: 2 buckets, 3 datasets, 6 tables, 3 service accounts and their grants to add.

### Step 4: function, trigger and alert

- **Goal:** a file in the data bucket starts the function. On `_READY`, it writes NDJSON to `processed/<group>/<upload-date>/`, loads each file 1:1 into its staging table (replacing it), runs the data checks and logs an `ERROR` on failure. An `ERROR` log sends an email. At most 2 instances; internal ingress only.
- **Files:** `function.tf`, `monitoring.tf` (a notification channel and an alert policy on a log filter; the alert email comes from a Terraform variable in `terraform.tfvars`, so it is never committed); the load and check code in `function/`; `scripts/upload_data.sh` (the files to `raw/<group>/<upload-date>/`, then `_READY` in its own command); the shell job also covers `scripts/`.
- **Offline check:** `terraform test` (the trigger's bucket, the accounts, the limits, the alert's filter); pytest with fake Cloud Storage and BigQuery clients.
- **GCP check:** `terraform plan`: the function, the trigger, the source object and the 2 monitoring resources to add.

### Step 5: cleaned and analysis views

- **Goal:** the cleaned views rename, fix types, derive fields and look up names: the date in `Europe/Budapest`, the article base URL and the author as configuration, the local rules for unknown IDs. The analysis views answer one question each.
- **Files:** `templates/cleaned/<view>.sql.tftpl`, `templates/analysis/<view>.sql.tftpl`, the views in `bigquery.tf`.
- **Offline check:** `terraform test` (each view reads the right dataset; the configuration values reach the SQL).
- **GCP check:** `terraform plan`: 9 views to add. The SQL itself is proven in step 6.

### Step 6: deployment

The deployment runs one cycle on GCP: `apply`, the upload of the raw data, the GCP checks, then `destroy`. It can run in one of two ways, by hand or from GitHub Actions; both apply the same Terraform configuration and give the same result.

|                   | By hand                                               | From GitHub Actions                                                        |
| ----------------- | ----------------------------------------------------- | -------------------------------------------------------------------------- |
| **Started by**    | The maintainer, in a terminal on the laptop           | The maintainer, with a manual workflow (`workflow_dispatch`)               |
| **Data**          | The real export in `data/raw/`, which is not committed | The dummy data in `data/dummy_raw/`                                        |
| **Access to GCP** | The maintainer's own login, with `Owner`              | Workload Identity Federation, with no service account key                  |
| **Local values**  | `terraform.tfvars` and `backend.hcl`, git-ignored     | The secrets of the GitHub environment `dev`, masked in the public logs     |
| **`destroy`**     | The last command of the runbook                       | A second manual workflow, started after the results have been checked     |
| **Files**         | The manual deployment runbooks                        | `.github/workflows/deploy.yml` and `destroy.yml`; the GitHub Actions deployment runbook |

- **Access from GitHub Actions:** Part A adds a workload identity pool, a GitHub provider that accepts only this repository (any branch, so a changed workflow can be tried before its merge), and a deployer service account with the roles Part B needs. The new elements are in `bootstrap/bootstrap.sh` and `cloud_story.md`.
- **The dummy data:** it also serves the tests.
- **Offline check:** ShellCheck on `bootstrap/bootstrap.sh`; the checks workflow still passes.
- **GCP check, each run, both ways:** the function logs a line per file; the data checks return 0 failures; every analysis view returns rows; `destroy` removes every Part B resource.
