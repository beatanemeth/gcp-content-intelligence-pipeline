# Content intelligence platform: data pipeline with GCP deployment

This repository rebuilds a local Docker and Jupyter project, the [Wix Content Intelligence Pipeline](https://github.com/beatanemeth/Wix-Content-Intelligence-Pipeline), as a **cloud data pipeline on GCP**. The pipeline is a **standalone Terraform module** that a company's existing GCP platform can add without changing the platform's code. The focus is **Data Engineering**.

Every design decision lives in the [planning folder](docs/planning/); this repository implements it.

> **Authorship note:** Planned by me, implemented with Claude Code. Content by me, wording by Claude.

<br>

## The story

- **Part A (the platform):** Team A runs a shared GCP project with billing, a budget, the enabled APIs, the Terraform state bucket and the Cloud Storage event permission. Here, `bootstrap/bootstrap.sh` stands in for it.
- **Part B (the feature):** Team B adds the content pipeline to that project as a standalone Terraform module, and creates and destroys it as needed.
- **Ownership rule:** a resource that a second feature would need belongs to Part A; everything else belongs to Part B, which changes nothing in Part A.
- **Details:** [the story and Part A's elements](docs/planning/cloud_story.md).

<br>

## How it works

![Content pipeline overview](docs/assets/content_pipeline_overview.png)

| Stage          | Service                                  | What happens                                                                                             |
| -------------- | ---------------------------------------- | -------------------------------------------------------------------------------------------------------- |
| **Upload**     | Upload script (laptop)                   | Each group's files go to the data bucket, `raw/<group>/<upload-date>/`; a `_READY` marker last           |
| **Processing** | Cloud Run function, started by Eventarc  | On the marker: removes the Wix wrapper, cleans HTML, writes NDJSON to `processed/<group>/<upload-date>/` |
| **Staging**    | BigQuery `content_pipeline_dev_staging`  | 6 tables with Wix field names and strict schemas; each load replaces its table                           |
| **Checks**     | The function, then Cloud Monitoring      | The data checks run after the loads; a failure logs an `ERROR`, and the `ERROR` sends an alert email     |
| **Cleaning**   | BigQuery `content_pipeline_dev_cleaned`  | 3 views (`articles`, `blog_posts`, `content`): renamed, typed, names looked up                           |
| **Analysis**   | BigQuery `content_pipeline_dev_analysis` | 6 views: one answer per content question                                                                 |

---

<br>

- **The upload script:** `scripts/upload_data.sh` uploads each group's files, then its marker. It changes the cloud, so it never runs in CI.
- **2 meanings of "raw":** on the laptop, `data/dummy_raw/` (made-up, committed) and `data/raw/` (the real exports, git-ignored); in the data bucket, `raw/` (the uploads) and `processed/` (the function's NDJSON), both kept by upload date.
- **Names:** every cloud name carries the environment, such as `content-pipeline-dev-processor`; the data bucket adds a random suffix.
- **The 6 questions:** one analysis view each; the list is in [the plan](docs/planning/cloud_pipeline.md#the-6-analysis-views).

<br>

<br>

## Repository layout

In production this would be four repositories; here they are folders of one:

| Repository in production | Folder here                           | Holds                                                                                                                              |
| ------------------------ | ------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------- |
| **Python code**          | `function/`, `tests/function/`        | The function that unwraps, cleans, loads and checks the exports; tests                                                             |
| **Terraform module**     | `terraform/modules/content_pipeline/` | Part B: buckets, BigQuery, service accounts, the function, the alert; [its contract](terraform/modules/content_pipeline/README.md) |
| **Terraform caller**     | `terraform/envs/dev/`                 | One environment: provider, state backend, the module call                                                                          |
| **Docs**                 | `docs/`                               | The plan, the deployment runbooks and the records of a real run                                                                    |

---

<br>

The other folders support all four:

- `bootstrap/` (the Part A stand-in),
- `scripts/` (the upload),
- `data/` (the dummy exports) and
- `.github/workflows/` (the checks, with no GCP access, and the deployment).

<br>

```text
.
├── .claude/                        # Claude Code rules, skills and settings
├── .githooks/                      # merge messages, no commits on main; README: the local Git set-up
├── .github/workflows/
│   ├── checks.yml                  # CI on every pull request, with no GCP access: Python, shell, Terraform
│   └── deploy.yml, destroy.yml     # one cycle on GCP with the dummy data, each started by hand
├── bootstrap/bootstrap.sh          # Part A stand-in: the project, budget, APIs and state bucket
├── data/
│   ├── dummy_raw/                  # made-up exports: articles/ and blogs/; the real ones stay off the repository
│   └── dummy_cleaned/              # the expected cleaning result, for the tests
├── docs/
│   ├── assets/                     # the pipeline diagram
│   ├── deployment/                 # runbooks, one folder per deployment: manual/, github_actions/
│   ├── planning/                   # the story, the pipeline, the cleaning decisions
│   └── real_run/                   # records of one run per deployment: manual/, github_actions/
├── function/                       # Python code: main.py, articles.py, data_checks.sql, requirements.txt
├── scripts/upload_data.sh          # uploads the exports to the data bucket
├── terraform/
│   ├── envs/dev/                   # Terraform caller: provider, backend, module block; *.example files
│   └── modules/content_pipeline/   # Terraform module (Part B)
│       ├── *.tf                    # storage, bigquery, iam, function, monitoring; inputs and outputs
│       ├── README.md               # the module's contract: inputs, outputs, resources, grants
│       ├── schemas/                # one JSON schema per staging table
│       ├── templates/              # cleaned/ and analysis/ view SQL
│       └── tests/                  # *.tftest.hcl, mocked Google provider
├── tests/function/                 # pytest with fake Cloud Storage and BigQuery clients
├── CLAUDE.md                       # project guide for Claude Code
├── pyproject.toml, uv.lock         # Python version, dependencies, Ruff, Pyright and pytest settings
├── .tflint.hcl, .gitignore
├── LICENSE
└── README.md
```

<br>

## Main technologies used

- **Infrastructure as code:** Terraform with the Google, archive, random and time providers
- **Processing:** Python 3.14, Beautiful Soup, Functions Framework, the Cloud Storage and BigQuery client libraries
- **Data:** BigQuery SQL: staging tables, cleaned and analysis views
- **Quality:** pytest, Ruff, Pyright, TFLint, ShellCheck
- **Simulation:** a mocked Google provider for `terraform test`; fake cloud clients for pytest
- **Tooling and CI:** uv, GitHub Actions

<br>

## Run it yourself

All commands run on the laptop and need no GCP credentials. Run them from the repository root unless noted.

### Prerequisites

- **uv:** installs Python 3.14 and the locked dependencies
- **Terraform** 1.16.5
- **TFLint** 0.64.0
- **ShellCheck**, for the shell check
- **No GCP account:** nothing in this section needs credentials

### Operating system used

- Linux Mint 21.2

### Set-up

```bash
uv sync                                       # .venv with Python 3.14 and the locked dependencies
git config core.hooksPath .githooks           # the Git hooks; the full set-up is in .githooks/README.md
tflint --init --config "$(pwd)/.tflint.hcl"   # installs the pinned TFLint plugins
```

### Python checks

```bash
uv run ruff check            # lint
uv run ruff format --check   # format
uv run pyright               # types
uv run pytest                # the cleaning, the entry point, the loads and the data checks
```

- **`pytest`:** cleans the dummy exports and compares them with `data/dummy_cleaned/`, checks every cleaned record against its staging schema, and runs the function on fake upload events with fake Cloud Storage and BigQuery clients. Expected: `32 passed`.

### Terraform checks

```bash
terraform fmt -check -recursive terraform

cd terraform/envs/dev
terraform init -backend=false   # no state bucket, no login
terraform validate              # also validates the module it calls

cd ../../modules/content_pipeline
terraform init -backend=false
terraform test                  # simulated: mocked Google provider

cd ../../..
tflint --recursive --config "$(pwd)/.tflint.hcl"
```

- **`terraform test`:** runs `plan` or `apply` on the buckets, the 3 BigQuery datasets with their tables and views, the 3 service accounts and their grants, the function with its trigger and the alert against a mocked provider, and checks their names, settings and scopes. Expected: `20 passed, 0 failed`.

### Shell check

```bash
shellcheck bootstrap/*.sh scripts/*.sh   # lints the scripts; runs none of them
```

CI runs the same checks on every pull request: [checks.yml](.github/workflows/checks.yml).

<br>

## Deployment

The pipeline deploys in one of two ways. Choose one and follow the runbooks of its folder; each folder is complete on its own.

| Deployment                    | Folder                                                             | Part A: the GCP project, once                                                      | Part B: the pipeline, every run                                                                                                                                  |
| ----------------------------- | ------------------------------------------------------------------ | ---------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Manual, from the terminal** | [docs/deployment/manual/](docs/deployment/manual/)                 | [Platform set-up](docs/deployment/manual/runbook_part_a_platform_setup.md)         | [Manual deployment](docs/deployment/manual/runbook_part_b_deployment.md) or its [recorded version](docs/deployment/manual/runbook_part_b_deployment_recorded.md) |
| **GitHub Actions**            | [docs/deployment/github_actions/](docs/deployment/github_actions/) | [Platform set-up](docs/deployment/github_actions/runbook_part_a_platform_setup.md) | [Deployment from GitHub Actions](docs/deployment/github_actions/runbook_part_b_deployment.md)                                                                    |

**Part A:** both platform set-ups run the same `bootstrap/bootstrap.sh`. The GitHub Actions one sets `GITHUB_REPO`, so the script also creates the access that the workflow signs in with.

### Manual, from the terminal

The [manual deployment](docs/deployment/manual/runbook_part_b_deployment.md) deploys the pipeline with Terraform from your laptop, runs it on the data, checks the result and destroys it. The [recorded version](docs/deployment/manual/runbook_part_b_deployment_recorded.md) runs the same steps and saves each command's output to a text file.

**Real run:** the [records of one manual deployment](docs/real_run/manual/) on GCP: the terminal output of each recorded command and the Console screenshots.

### GitHub Actions

The [Deploy workflow](.github/workflows/deploy.yml) runs the same cycle on the dummy data, started by hand. Part B stays deployed until the [Destroy workflow](.github/workflows/destroy.yml), also started by hand, removes it. Both sign in to GCP with Workload Identity Federation, so no service account key exists.

**Real run:** the [records of one cycle from GitHub Actions](docs/real_run/github_actions/) on GCP: the log of the steps that prove each run and a screenshot of each run.
