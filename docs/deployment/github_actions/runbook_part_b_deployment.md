# Runbook: deployment from GitHub Actions

> One cycle on GitHub, in 2 workflows started by hand: the [Deploy workflow](../../../.github/workflows/deploy.yml) deploys the pipeline (Part B) to `dev`, runs it on the dummy data and checks the result; the [Destroy workflow](../../../.github/workflows/destroy.yml) removes it again, once you have looked at the results. It changes a real GCP project. Part A must exist first, with its GitHub Actions access: [platform set-up](runbook_part_a_platform_setup.md).
>
> **Runbooks, in order:** [platform set-up](runbook_part_a_platform_setup.md), then deployment from GitHub Actions (this runbook). The manual deployment has its own runbooks in [manual/](../manual/).

| Part                                                    | When                             | Cost                                           |
| ------------------------------------------------------- | -------------------------------- | ---------------------------------------------- |
| [What the workflows do](#what-the-workflows-do)         | Read once                        | None                                           |
| [Before you start](#before-you-start)                   | Once                             | None                                           |
| [1. Before the first run](#1-before-the-first-run)      | Once per repository              | None                                           |
| [2. Run the Deploy workflow](#2-run-the-deploy-workflow) | Every cycle                     | As a manual run, until part 3 runs             |
| [3. Run the Destroy workflow](#3-run-the-destroy-workflow) | After every Deploy run, also a failed one | Stops the cost                    |
| [4. Keep the records](#4-keep-the-records)              | After a successful cycle, optional | None                                         |
| [5. When a run fails](#5-when-a-run-fails)              | Only after a failed run          | Until the resources are destroyed              |

<br>

## What the workflows do

The 2 workflows run the cycle of the [manual runbook](../manual/runbook_part_b_deployment.md), with the dummy data in `data/dummy_raw/`:

| Workflow step              | What it does                                                         | Manual runbook |
| -------------------------- | -------------------------------------------------------------------- | -------------- |
| **Sign in to GCP**         | Exchanges the run's GitHub token for the deployer's GCP credentials  | 1.1            |
| **Mask the project number** | Hides the project number in the public logs, as the secrets are hidden | None           |
| **Init**                   | Connects Terraform to the state bucket                               | 1.4            |
| **Plan** and **Apply**     | Deploys Part B                                                       | 2.1 and 2.2    |
| **Upload the dummy data**  | `scripts/upload_data.sh`                                             | 3.1            |
| **Data checks**            | Waits for the loads, up to 5 minutes, until every check has 0 failures | 4.1          |
| **Function logs**          | Prints the function's log lines                                      | 3.2            |
| **Every view returns rows** | Counts the rows of the 9 views                                      | 4.2            |

**The Destroy workflow** signs in, masks the project number and runs `Init` as above. Its step **Destroy** then removes Part B and checks that the state is empty (manual runbook 5.1 and 5.2).

**Trigger:** only by hand (`workflow_dispatch`), by someone with write access to the repository, for both workflows. A push, a pull request or a schedule never starts them.

**Any branch of this repository can deploy,** so a changed workflow or Terraform module can be tried on GCP before its merge ([why that is acceptable here](../../planning/cloud_story.md#addition-deployment-from-github-actions)). A run uses the workflow and the code of the branch it starts from. These 2 checks keep everyone else out:

| Check                  | Where it is set                                                     | What it blocks                                             |
| ---------------------- | ------------------------------------------------------------------- | ---------------------------------------------------------- |
| **Write access**       | The repository's settings on GitHub                                 | Only people with write access can start a run; forks and pull requests cannot |
| **Repository condition** | `assertion.repository == '<repository>'` in `bootstrap/bootstrap.sh`, step 8, and the `principalSet` of step 10 | GCP refuses a GitHub token from any other repository |

Every branch deploys to the same `dev` environment and state. A run of either workflow waits until a running one ends. Run the Destroy workflow before the next Deploy run, so each Deploy run starts from an empty state.

<br>

## Before you start

- **Part A:** the [platform set-up](runbook_part_a_platform_setup.md) is done, with `GITHUB_REPO` set.
- **Folder:** every command runs in a terminal on your laptop, in the **repository root**.
- **Your values in capitals:** a word such as `YOUR_PROJECT_ID` stands for your own value. Replace the whole word, in the commands and in the secrets.
- **GitHub CLI, optional:** logged in to an account with write access to the repository. Without it, use the browser: every step that uses `gh` also gives the browser's way.

```bash
gh auth status
```

Expected: `Logged in to github.com account YOUR_GITHUB_USER`.

**Set the project ID once,** as in the [platform set-up](runbook_part_a_platform_setup.md#before-you-start):

```bash
PROJECT_ID=YOUR_PROJECT_ID
echo "$PROJECT_ID"
```

<br>

## 1. Before the first run

The workflow cannot read your git-ignored `terraform.tfvars` and `backend.hcl`. It reads the same values from the secrets of a GitHub environment named `dev`. GitHub masks a secret's value in the logs, which anyone can read in a public repository.

Done once, in this order:

| # | What                                 | Where                        | How                                                                                        | Done when                                                                |
| - | ------------------------------------ | ---------------------------- | ------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------ |
| 1 | **GCP access for GitHub Actions**    | Terminal                     | Step 1.2 of the [platform set-up](runbook_part_a_platform_setup.md#12-run-the-script): `bootstrap/bootstrap.sh` with `GITHUB_REPO` | It prints `GCP_WORKLOAD_IDENTITY_PROVIDER: ...` and `GCP_DEPLOYER: ...` |
| 2 | **The environment `dev`**            | GitHub, **Settings**         | [1.1](#11-the-environment)                                                                 | **Environments** lists `dev`                                             |
| 3 | **The 7 secrets**                    | GitHub, the `dev` environment | [1.2](#12-the-secrets), with the 2 values of row 1                                        | **Environment secrets** lists the 7 names                                |
| 4 | **The workflows on `main`**          | GitHub, the pull request     | [1.3](#13-the-workflows-on-main)                                                           | **Actions** lists **Deploy** and **Destroy**                             |

Rows 2 and 3 need no terminal. Row 1 must come before row 3, because the 2 GCP values exist only after it.

### 1.1 The environment

In the repository on GitHub, open **Settings**, then **Environments**, then **New environment**, and name it `dev`.

- **Deployment branches and tags:** keep **No restriction**, so a run can start from any branch.
- **Required reviewers:** add none. The Destroy workflow would wait for an approval too.

### 1.2 The secrets

A secret is a name and a value. The workflow needs 7 secrets. First collect the 7 values, then add them in the browser.

#### Find the values

The values come from 2 places:

- **The platform set-up:** your project ID, and the terminal output of its step 1.2. That output's last lines look like `NAME: value`. Copy **only the text after the colon and the space**.
- **Your own choice:** 3 values that the pipeline writes into its alerts and its data. The manual deployment keeps the same values in `terraform/envs/dev/terraform.tfvars`; if you have that file, copy them from it.

| Secret name                      | Value                                                                    | Example of a value                                                                         |
| -------------------------------- | ------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------ |
| `GCP_PROJECT_ID`                 | Your project ID, as `PROJECT_ID` in the platform set-up                  | `my-project-123`                                                                           |
| `TF_STATE_BUCKET`                | Your project ID followed by `-tfstate`: Part A's state bucket            | `my-project-123-tfstate`                                                                   |
| `GCP_WORKLOAD_IDENTITY_PROVIDER` | Step 1.2's output, the line `GCP_WORKLOAD_IDENTITY_PROVIDER: ...`        | `projects/123456789012/locations/global/workloadIdentityPools/github/providers/content-pipeline` |
| `GCP_DEPLOYER`                   | Step 1.2's output, the line `GCP_DEPLOYER: ...`                          | `content-pipeline-deployer@my-project-123.iam.gserviceaccount.com`                         |
| `ALERT_EMAIL`                    | The email address that receives the function's error alerts              | `you@example.com`                                                                          |
| `ARTICLE_AUTHOR`                 | The author's name, the same for every article                            | `Dr. Lorem Ipsum`                                                                          |
| `ARTICLE_BASE_URL`               | The site's address, the start of every article's link: `https://` and no trailing slash | `https://example.com`                                                                      |

**Read the 7 values in the terminal:** after the platform set-up, in the repository root. No command changes anything:

```bash
gcloud auth login                     # the commands below need it
gcloud projects list                  # GCP_PROJECT_ID: the PROJECT_ID column
PROJECT_ID=YOUR_PROJECT_ID
echo "$PROJECT_ID-tfstate"            # TF_STATE_BUCKET
gcloud iam workload-identity-pools providers describe content-pipeline \
  --project="$PROJECT_ID" --location=global --workload-identity-pool=github \
  --format="value(name)"              # GCP_WORKLOAD_IDENTITY_PROVIDER
gcloud iam service-accounts list --project="$PROJECT_ID" \
  --filter="email:content-pipeline-deployer@" --format="value(email)"   # GCP_DEPLOYER
grep -E '^(alert_email|article_author|article_base_url)' terraform/envs/dev/terraform.tfvars   # the other 3
```

Expected: one value per command; the provider's name starts with `projects/` and your project number. The last command prints each value as `name = "value"`: paste only the text between the quotes. Without `terraform.tfvars`, choose the 3 values yourself.

#### Add them in the browser

1. On GitHub, open the repository, then click **Settings** at the top.
2. In the left sidebar, click **Environments**, then click `dev`.
3. Under **Environment secrets**, click **Add environment secret**.
4. In **Name**, type the secret name from the first column of the table, e.g. `GCP_PROJECT_ID`.
5. In **Value**, paste the value you found. Add no quotes and no spaces.
6. Click **Add secret**. The new name appears under **Environment secrets**.
7. Repeat steps 3 to 6 for each of the other 6 names.

Expected: **Environment secrets** lists the 7 names.

**A wrong value:** GitHub never shows a saved value again, not even to you. To correct one, click the pencil icon on its row and paste the right value.

#### Or add them with `gh`

Without `--body`, `gh` asks for the value, so it stays out of the shell history.

```bash
gh secret set GCP_PROJECT_ID --env dev --body "$PROJECT_ID"
gh secret set TF_STATE_BUCKET --env dev --body "$PROJECT_ID-tfstate"
gh secret set GCP_WORKLOAD_IDENTITY_PROVIDER --env dev   # the value step 1.2 of the platform set-up printed
gh secret set GCP_DEPLOYER --env dev                     # the value step 1.2 of the platform set-up printed
gh secret set ALERT_EMAIL --env dev                      # the email address for the alerts
gh secret set ARTICLE_AUTHOR --env dev                   # the author's name
gh secret set ARTICLE_BASE_URL --env dev                 # the site's address
gh secret list --env dev
```

Expected: `gh secret list` shows the 7 names.

### 1.3 The workflows on `main`

GitHub offers **Run workflow** only once a workflow file is on the default branch. Merge the pull request that adds `deploy.yml` and `destroy.yml`. Expected: **Actions** lists **Deploy** and **Destroy**, and each page shows **Run workflow**. After that, a run can start from any branch.

**Two separate rules:** GitHub needs each workflow file on `main` once, to know that the workflow exists. **No restriction** in step 1.1 applies to every run: it lets a run from any branch read the secrets. A run uses the workflow and the code of the branch chosen in **Run workflow**, not those of `main`.

<br>

## 2. Run the Deploy workflow

### 2.1 Start it

`main`, or any branch pushed to GitHub, such as `feature/deployment`:

```bash
gh workflow run deploy.yml --ref BRANCH
```

Expected: `Created workflow_dispatch event for deploy.yml at BRANCH`. In the browser, the same is **Actions**, then **Deploy**, then **Run workflow**, where you choose the branch.

A second run started meanwhile waits until the first one ends: both use the same Terraform state.

### 2.2 Watch it

```bash
gh run watch
```

Choose the newest **Deploy** run. **In the browser:** open **Actions**, then the newest **Deploy** run, then the job `cycle`. The page updates while the run goes on, and each step opens to its log.

Expected: every step succeeds, in about 10 to 15 minutes. In the step logs:

- **Plan:** `Plan: 37 to add, 0 to change, 0 to destroy.`
- **Apply:** `Apply complete! Resources: 37 added, 0 changed, 0 destroyed.`
- **Data checks:** a line per attempt; the last one is `0 failures`.
- **Every view returns rows:** 9 lines, each with more than 0 rows.

**Part B stays deployed** after the run and costs money until [part 3](#3-run-the-destroy-workflow). Look at the results first if you like, e.g. the tables and views in the BigQuery Console.

<br>

## 3. Run the Destroy workflow

Run it after every Deploy run, also after a failed one: a Deploy run that reached `Apply` leaves its resources in place.

### 3.1 Start it

The same branch as the Deploy run:

```bash
gh workflow run destroy.yml --ref BRANCH
```

Expected: `Created workflow_dispatch event for destroy.yml at BRANCH`. In the browser, the same is **Actions**, then **Destroy**, then **Run workflow**.

### 3.2 Watch it

```bash
gh run watch
```

Choose the newest **Destroy** run. **In the browser:** open **Actions**, then the newest **Destroy** run, then the job `destroy`.

Expected: every step succeeds. The log of the step **Destroy** ends with `Destroy complete! Resources: 37 destroyed.`, then `Resources left in the state: none`. Part A stays.

<br>

## 4. Keep the records

GitHub deletes the logs of a run after 90 days by default. To keep the proof of a successful cycle, save 4 files in `docs/real_run/github_actions/`: a screenshot and a log for each run, with the same name.

| Run     | Screenshot        | Log               |
| ------- | ----------------- | ----------------- |
| Deploy  | `run_deploy.png`  | `run_deploy.txt`  |
| Destroy | `run_destroy.png` | `run_destroy.txt` |

### 4.1 The screenshots

- **`run_deploy.png`:** open the Deploy run's page (**Actions**, then the run, then the job `cycle`). Expected: every step in green, with its duration.
- **`run_destroy.png`:** the same for the Destroy run and its job `destroy`.

### 4.2 The logs

```bash
DEPLOY_RUN_ID="$(gh run list --workflow=deploy.yml --status=success --limit=1 --json databaseId --jq '.[0].databaseId')"
DESTROY_RUN_ID="$(gh run list --workflow=destroy.yml --status=success --limit=1 --json databaseId --jq '.[0].databaseId')"
mkdir -p docs/real_run/github_actions
gh run view "$DEPLOY_RUN_ID" --log \
  | grep -E $'\t(Data checks|Every view returns rows)\t' \
  | sed -e 's/\xEF\xBB\xBF//g' -e 's/\x1b\[[0-9;]*m//g' \
  | grep -v -e 'RequestsDependencyWarning' -e 'warnings.warn("urllib3' \
  > docs/real_run/github_actions/run_deploy.txt
gh run view "$DESTROY_RUN_ID" --log \
  | grep -E $'\tDestroy\t' \
  | sed -e 's/\xEF\xBB\xBF//g' -e 's/\x1b\[[0-9;]*m//g' \
  > docs/real_run/github_actions/run_destroy.txt
wc -l docs/real_run/github_actions/run_deploy.txt docs/real_run/github_actions/run_destroy.txt
```

Expected: about 90 lines in `run_deploy.txt`, from the 2 steps that prove the Deploy run, and about 2,200 in `run_destroy.txt`, which lists every attribute of the 37 resources, as in the manual run's `s5.1_destroy.txt`.

- **`sed`:** removes the terminal colour codes, which a text file shows as `[31m`, and the byte order mark at the start of each step's log.
- **`grep -v`:** removes the 2-line warning that `bq` prints before each query about its own Python packages.

**In the browser:** open each run's page and click its job. At the upper right of the log, open the gear icon (**Show options**) and click **Download log archive**. The archive holds one file per step, named by its number and name. Unzip the Deploy run's archive and save its 2 steps as one file:

```bash
LOG_DIR="$(mktemp -d)"
unzip -q PATH_TO_THE_DEPLOY_ARCHIVE.zip -d "$LOG_DIR"
mkdir -p docs/real_run/github_actions
find "$LOG_DIR" -type f \( -name '*Data checks*' -o -name '*Every view returns rows*' \) | sort -V \
  | xargs -d '\n' cat \
  | sed -e 's/\xEF\xBB\xBF//g' -e 's/\x1b\[[0-9;]*m//g' \
  | grep -v -e 'RequestsDependencyWarning' -e 'warnings.warn("urllib3' \
  > docs/real_run/github_actions/run_deploy.txt
```

Then the Destroy run's archive, with its step **Destroy**:

```bash
LOG_DIR="$(mktemp -d)"
unzip -q PATH_TO_THE_DESTROY_ARCHIVE.zip -d "$LOG_DIR"
find "$LOG_DIR" -type f -name '*_Destroy*' \
  | xargs -d '\n' cat \
  | sed -e 's/\xEF\xBB\xBF//g' -e 's/\x1b\[[0-9;]*m//g' \
  > docs/real_run/github_actions/run_destroy.txt
wc -l docs/real_run/github_actions/run_deploy.txt docs/real_run/github_actions/run_destroy.txt
```

Expected: the same line counts as with `gh`. Delete the 2 archives afterwards: they hold the values that the next command replaces.

**Replace the values GitHub does not mask:** GitHub masks the secrets and the project number, but not the bucket suffix and the Cloud Run URL hash. Replace them with the placeholders of the manual run's records. Part B is destroyed by now, so the commands read the values from the logs:

```bash
LOGS=(docs/real_run/github_actions/run_deploy.txt docs/real_run/github_actions/run_destroy.txt)
SUFFIX="$(grep -ohE 'content-pipeline-dev-data-[a-z0-9]+' "${LOGS[@]}" | head -1 | sed 's/.*-//')"
SERVICE_HASH="$(grep -ohE 'content-pipeline-dev-processor-[a-z0-9]+-[a-z]+\.a\.run\.app' "${LOGS[@]}" | head -1 | sed -E 's/.*processor-([a-z0-9]+)-.*/\1/')"
echo "$SUFFIX $SERVICE_HASH"
sed -i -e "s/$SUFFIX/YOUR_SUFFIX/g" -e "s/$SERVICE_HASH/YOUR_SERVICE_HASH/g" "${LOGS[@]}"
```

Expected: `echo` prints 2 values, an 8-character suffix and a 10-character hash. If it prints an empty value, stop: `sed` would then have nothing to replace.

**Check before you commit:** the secrets and the project number appear as `***`, but search for them and the 2 replaced values anyway:

```bash
PROJECT_NUMBER="$(gcloud projects describe "$PROJECT_ID" --format='value(projectNumber)')"
grep -c -e "$PROJECT_ID" -e "$PROJECT_NUMBER" -e "$SUFFIX" -e "$SERVICE_HASH" "${LOGS[@]}"
```

Expected: `0` for each file.

<br>

## 5. When a run fails

Read the failed step's log first. A failed Deploy run leaves what it created until the Destroy workflow runs, so run [part 3](#3-run-the-destroy-workflow) after it.

| Symptom                                                          | Cause                                                         | Fix                                                                                                    |
| ---------------------------------------------------------------- | ------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------ |
| `Sign in to GCP` fails                                           | The 5-minute wait after the platform set-up; a wrong `GCP_WORKLOAD_IDENTITY_PROVIDER` or `GCP_DEPLOYER` | Wait, check the 2 secrets against step 1.2 of the platform set-up, then start a new run |
| `Plan`, `Apply` or `Destroy` fails with `Error 403` and a permission | The deployer lacks a role                                 | Add the role that holds the permission to `DEPLOYER_ROLES` in `bootstrap/bootstrap.sh`, run step 1.2 of the platform set-up again, wait 5 minutes, then start the failed workflow again |
| `Data checks` runs out of attempts                               | The function failed or never ran                              | Read `Function logs`; the causes are those of step 3.2 of the [manual runbook](../manual/runbook_part_b_deployment.md#32-the-functions-logs) |
| `Destroy` fails                                                  | A resource could not be removed                               | The resources remain and cost money. Read the step's log and start the Destroy workflow again; if it fails again, run part 5 of the [manual runbook](../manual/runbook_part_b_deployment.md#5-remove-everything) from your laptop; it needs its part 1 first |
