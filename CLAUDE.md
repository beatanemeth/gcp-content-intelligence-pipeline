# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working in this repository. General working rules live in `.claude/rules/`.

<br>

## Project context

- **Purpose:** a portfolio project: the content intelligence data pipeline, rebuilt with new ideas in **Python** and **SQL** and deployed to **GCP** with **Terraform**, with CI in **GitHub Actions**.
- **Goals:** `brainstorming/INFO_BOOTSTRAP_<YYYY-MM-DD>.md` (local, git-ignored) are the starting files of the Claude set-up, one per run; the newest holds the current goals. They are the maintainer's own files: read them, never edit them.
- **Implementation:** this repository holds the code: Python functions, BigQuery SQL, Terraform and GitHub Actions workflows.
- **Plan:** every design decision lives in [docs/planning/README.md](docs/planning/README.md). This repository implements it; it does not re-decide it.
- **Progress:** [brainstorming/claude/progress.md](brainstorming/claude/progress.md) records the merged branches, the steps done, the deviations from the plan and the next step. Read it at the start of a session.
- **A new tool or dependency:** propose its `.claude/settings.json` lines (allow its offline checks, ask before it changes anything, deny what acts outside the repository) and its `.gitignore` lines in the same change. Write them only after the maintainer agrees.
- **Branches, commits and pull requests:** through `/branch` and `/commit`; the conventions are in `.claude/skills/commit/conventions.md`.

<br>

## Repository layout

| Path             | Holds                                                                                    |
| ---------------- | ---------------------------------------------------------------------------------------- |
| `docs/planning/` | The design of the pipeline and the plan, step by step (`README.md`)                      |
| `docs/claude/`   | Reference docs for Claude, linked from the rules                                         |
| `brainstorming/` | The maintainer's local notes; git-ignored. Claude writes only in `brainstorming/claude/` |
| `.claude/`       | The rules, the skills and the permissions                                                |
| `.githooks/`     | The Git hooks (merge messages, no commits on `main`) and the local Git set-up            |

<br>

## Documentation

- [Python standard library](https://docs.python.org/3/library/index.html)
- [uv](https://docs.astral.sh/uv/)
- [Ruff](https://docs.astral.sh/ruff/)
- [Pyright](https://microsoft.github.io/pyright/)
- [NumPy Style](https://numpydoc.readthedocs.io/en/latest/format.html)
- [GitHub Actions](https://docs.github.com/actions)
- [Conventional Commits](https://gist.github.com/qoomon/5dfcdf8eec66a051ecd85625518cfd13)
- [Conventional Branch](https://conventionalbranch.org/)

### Deployment

- [Terraform](https://developer.hashicorp.com/terraform/docs)
- [Terraform Google provider](https://registry.terraform.io/providers/hashicorp/google/latest/docs)
- [Terraform Registry: providers](https://registry.terraform.io/browse/providers)
- [Terraform on GCP: getting started](https://developer.hashicorp.com/terraform/tutorials/gcp-get-started/install-cli)
- [GCP and Terraform overview](https://docs.cloud.google.com/docs/terraform/terraform-overview)
- [gcloud CLI reference](https://cloud.google.com/sdk/gcloud/reference)
- [IAM](https://cloud.google.com/iam/docs)

### Deployment from GitHub Actions

- [Workflow syntax](https://docs.github.com/en/actions/writing-workflows/workflow-syntax-for-github-actions)
- [Trigger a workflow](https://docs.github.com/en/actions/how-tos/write-workflows/choose-when-workflows-run/trigger-a-workflow)
- [Manually run a workflow](https://docs.github.com/en/actions/how-tos/manage-workflow-runs/manually-run-a-workflow)
- [Expressions](https://docs.github.com/en/actions/reference/workflows-and-actions/expressions)
- [Contexts](https://docs.github.com/en/actions/reference/workflows-and-actions/contexts)
- [Workflow commands](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-commands)
- [Deployments and environments](https://docs.github.com/en/actions/reference/workflows-and-actions/deployments-and-environments)
- [OpenID Connect reference](https://docs.github.com/en/actions/reference/security/oidc)
- [Configuring OpenID Connect in Google Cloud Platform](https://docs.github.com/en/actions/deployment/security-hardening-your-deployments/configuring-openid-connect-in-google-cloud-platform)
- [Logs and artifacts retention](https://docs.github.com/en/actions/how-tos/manage-workflow-runs/remove-workflow-artifacts)
- [google-github-actions/auth](https://github.com/google-github-actions/auth)
- [google-github-actions/setup-gcloud](https://github.com/google-github-actions/setup-gcloud)
- [hashicorp/setup-terraform](https://github.com/hashicorp/setup-terraform)
- [Terraform CLI environment variables](https://developer.hashicorp.com/terraform/cli/config/environment-variables)
- [Workload Identity Federation with deployment pipelines](https://docs.cloud.google.com/iam/docs/workload-identity-federation-with-deployment-pipelines)
- [gcloud: workload identity pool providers, update-oidc](https://docs.cloud.google.com/sdk/gcloud/reference/iam/workload-identity-pools/providers/update-oidc)
- [bq command-line tool reference](https://docs.cloud.google.com/bigquery/docs/reference/bq-cli-reference)
- [GitHub CLI manual](https://cli.github.com/manual/)

<br>

## Checks

Run in the folder that holds `pyproject.toml`. The settings are in `pyproject.toml`.

```bash
uv run ruff check            # lint rules
uv run ruff format --check   # formatting, without changing files
uv run pyright               # type checks
pytest                       # tests
```

Run in each Terraform folder (`terraform/envs/<env>/` and `terraform/modules/<app>/`).

```bash
terraform fmt -check          # formatting, without changing files
terraform init -backend=false # once: downloads the providers, no state
terraform validate            # syntax and references
terraform test                # module tests with mock_provider (modules only)
```

Run in the repository root. The settings are in `.tflint.hcl`.

```bash
tflint --recursive --config "$(pwd)/.tflint.hcl"   # Terraform lint rules for every folder
```

Run in the repository root after changing the files they cover.

```bash
python3 -m json.tool .claude/settings.json > /dev/null   # settings: valid JSON
grep -rnP '(\x{2014}.*){3}|^(#|\|).*\x{2014}' --include='*.md' --exclude-dir=brainstorming .   # em dashes in excess or in headings and tables: prints nothing
```
