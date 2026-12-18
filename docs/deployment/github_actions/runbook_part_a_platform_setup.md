# Runbook: deployment from GitHub Actions, platform set-up (Part A)

> The commands that create the platform the pipeline (Part B) is deployed into: the GCP project, the resources around it and the access that the Deploy workflow signs in with. In the [story](../../planning/cloud_story.md), Team A builds this platform; here `bootstrap/bootstrap.sh` stands in for Team A. The commands change a real GCP project; run them by hand, never in CI.
>
> **Runbooks, in order:** platform set-up (this runbook), then [deployment from GitHub Actions](runbook_part_b_deployment.md). The manual deployment has its own runbooks in [manual/](../manual/).

| Part                                             | When                                    | Cost                               |
| ------------------------------------------------ | --------------------------------------- | ---------------------------------- |
| [Before you start](#before-you-start)            | Once                                    | None                               |
| [1. Create Part A](#1-create-part-a)             | Once, before the workflow's first run   | None; the budget only sends alerts |
| [2. Check the result](#2-check-the-result)       | After part 1                            | None                               |
| [3. Hand over to Part B](#3-hand-over-to-part-b) | After part 2                            | None                               |
| [4. Remove Part A](#4-remove-part-a)             | Only when the whole project is finished | Stops every cost of the project    |

<br>

## What Part A is

| # | Element                                                                                                                   | Why Part B needs it                                                   |
| - | ------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------- |
| 1 | **Project** with billing linked                                                                                           | Every resource, permission and cost belongs to a project              |
| 2 | **Your `Owner` role** on the project                                                                                      | It allows you to create Part A's resources and grant its roles        |
| 3 | **Budget:** 10 a month, alerts at 50 %, 90 % and 100 %                                                                    | It warns by email when spending grows                                 |
| 4 | **Terraform state bucket:** `YOUR_PROJECT_ID-tfstate`                                                                     | Part B's Terraform records what it built in this bucket               |
| 5 | **APIs:** the 10 that Part B uses and the Billing Budget API                                                              | GCP allows a service only after its API is enabled in the project     |
| 6 | **Cloud Storage service agent:** `roles/pubsub.publisher`                                                                 | Cloud Storage publishes the "new file" events that start the function |
| 7 | **GitHub Actions access:** the 2 sign-in APIs, a workload identity pool, a GitHub provider and a deployer service account | The Deploy workflow signs in to GCP without a service account key     |

The reasons behind elements 1 to 6 are in [cloud_story.md](../../planning/cloud_story.md#part-a-elements), and those behind element 7 in [its addition](../../planning/cloud_story.md#addition-deployment-from-github-actions).

<br>

## Before you start

**_Everything in this runbook runs in a terminal on your laptop, except a new billing account_**: Google creates one only in the browser, because it needs a payment method. If you have no billing account yet, create it in the [Google Cloud console](https://console.cloud.google.com/billing) (**Billing**, then **Create account**), then come back to the terminal.

- **Folder:** every command runs in the **repository root**.
- **Tools:** the [Google Cloud CLI](https://docs.cloud.google.com/sdk/docs/install), which holds `gcloud`. Check it with `gcloud --version`. Terraform is not needed on your laptop: the Deploy workflow installs it on GitHub.
- **Your values in capitals:** a word such as `YOUR_PROJECT_ID` stands for your own value. Replace the whole word, and type no `<` or `>`: bash reads them as redirections. `bootstrap/bootstrap.sh` stops before any change if a value still holds `YOUR_`.
- **Billing account:** you can link projects to it (Billing Account Administrator or User).
- **Project ID:** a new ID, 6 to 30 characters: lowercase letters, digits and hyphens, starting with a letter. A **project ID** is _global and permanent_: no other project can use it, even after this one is deleted. Choose one you can keep.
- **GitHub repository:** your copy of this repository on GitHub, as `owner/repository`. It is the only repository whose workflow runs may deploy Part B.

**Set the three values once:** find the billing account's ID in the `ACCOUNT_ID` column of the list, such as `012345-6789AB-CDEF01`, then store the values in shell variables:

```bash
gcloud auth login              # the lists below need it
gcloud billing accounts list
gcloud projects list           # an existing Part A: its project ID
PROJECT_ID=YOUR_PROJECT_ID
BILLING_ACCOUNT=YOUR_BILLING_ACCOUNT_ID
GITHUB_REPO=YOUR_GITHUB_USER/gcp-content-intelligence-pipeline
echo "$PROJECT_ID $BILLING_ACCOUNT $GITHUB_REPO"
```

Expected: your project ID, your billing account's ID and your repository. The variables live only in this terminal; in a new terminal, set them again.

<br>

## 1. Create Part A

### 1.1 Log in

```bash
gcloud auth login
```

Expected: `You are now logged in as` and your account.

### 1.2 Run the script

```bash
PROJECT_ID="$PROJECT_ID" BILLING_ACCOUNT="$BILLING_ACCOUNT" GITHUB_REPO="$GITHUB_REPO" bootstrap/bootstrap.sh
```

Expected: one line per step, the 2 values for GitHub, then `Done.`:

```text
1. Project: YOUR_PROJECT_ID
2. Billing link
3. APIs
4. Budget: 10 per month, alerts at 50, 90 and 100 %
5. Terraform state bucket: gs://YOUR_PROJECT_ID-tfstate
6. Cloud Storage service agent: roles/pubsub.publisher
7. GitHub Actions sign-in: APIs and workload identity pool github
8. GitHub provider: YOUR_GITHUB_USER/gcp-content-intelligence-pipeline, any branch
9. Deployer service account: content-pipeline-deployer@YOUR_PROJECT_ID.iam.gserviceaccount.com
10. YOUR_GITHUB_USER/gcp-content-intelligence-pipeline may act as the deployer
GCP_WORKLOAD_IDENTITY_PROVIDER: projects/YOUR_PROJECT_NUMBER/locations/global/workloadIdentityPools/github/providers/content-pipeline
GCP_DEPLOYER: content-pipeline-deployer@YOUR_PROJECT_ID.iam.gserviceaccount.com
Done. Part A is ready for Part B: the Terraform foundation (step 3 of the plan).
```

Keep the 2 values: they become GitHub secrets in [part 3](#3-hand-over-to-part-b). The script stops at the first error. It is safe to run again: each step skips a result that already exists, and a new run prints the same 2 values.

- **One script for both deployments:** the manual deployment runs the same `bootstrap/bootstrap.sh` without `GITHUB_REPO`, and then the script skips steps 7 to 10. `GITHUB_REPO` is the only switch; nothing in the script needs to be commented out.
- **An existing Part A** from the manual deployment gets element 7 from the same command: steps 1 to 6 change nothing that already exists.
- **The deployer's roles** are listed in `DEPLOYER_ROLES` in the script: one predefined role per service that Part B uses, not `Owner`.
- **Propagation:** a new pool, provider or role can take up to 5 minutes to take effect. Wait that long before the first run.
- **The budget amount** is in the billing account's currency. A budget only sends alerts; it never stops spending.
- **The region** is `europe-west1`, set in the script; Part B uses the same value.

<br>

## 2. Check the result

Each command only reads. Your `Owner` role needs no check: creating a project makes its creator the owner.

### 2.1 Billing

```bash
gcloud billing projects describe "$PROJECT_ID" --format="value(billingEnabled)"
```

Expected: `True`.

### 2.2 Budget

```bash
gcloud billing budgets list --billing-account="$BILLING_ACCOUNT" --billing-project="$PROJECT_ID" --format="value(displayName)"
```

Expected: `YOUR_PROJECT_ID-budget`.

### 2.3 State bucket

```bash
gcloud storage buckets describe "gs://$PROJECT_ID-tfstate"
```

Expected: `location: EUROPE-WEST1`, versioning on and public access prevention `enforced`.

### 2.4 APIs

```bash
gcloud services list --enabled --project="$PROJECT_ID"
```

Expected: among others, the 11 APIs listed in `bootstrap/bootstrap.sh`, and `iamcredentials.googleapis.com` and `sts.googleapis.com` for the sign-in.

### 2.5 Service agent

```bash
gcloud projects get-iam-policy "$PROJECT_ID" --flatten="bindings[].members" \
  --filter="bindings.role=roles/pubsub.publisher" --format="value(bindings.members)"
```

Expected: `serviceAccount:service-YOUR_PROJECT_NUMBER@gs-project-accounts.iam.gserviceaccount.com`.

### 2.6 GitHub Actions access

```bash
gcloud iam workload-identity-pools providers describe content-pipeline \
  --project="$PROJECT_ID" --location=global --workload-identity-pool=github \
  --format="value(state, attributeCondition)"
gcloud iam service-accounts get-iam-policy "content-pipeline-deployer@$PROJECT_ID.iam.gserviceaccount.com" \
  --format="value(bindings.members)"
```

Expected:

- **Provider:** `ACTIVE`, with the condition `assertion.repository == 'YOUR_GITHUB_USER/gcp-content-intelligence-pipeline'`.
- **Deployer:** one `principalSet://...` member that ends in `attribute.repository/YOUR_GITHUB_USER/gcp-content-intelligence-pipeline`.
- **A Part A first set up for another repository:** the deployer shows 2 members, the old repository's and this one's. Harmless: the provider accepts only this repository's tokens.

<br>

## 3. Hand over to Part B

The Deploy workflow reads Part A's values from the secrets of the GitHub environment `dev`. Step 1.2 of the [GitHub Actions deployment runbook](runbook_part_b_deployment.md#12-the-secrets) adds them; these 4 come from Part A:

| Secret                           | Value                                           |
| -------------------------------- | ----------------------------------------------- |
| `GCP_PROJECT_ID`                 | `YOUR_PROJECT_ID`                               |
| `TF_STATE_BUCKET`                | `YOUR_PROJECT_ID-tfstate`                       |
| `GCP_WORKLOAD_IDENTITY_PROVIDER` | The line `GCP_WORKLOAD_IDENTITY_PROVIDER: ...` of step 1.2 |
| `GCP_DEPLOYER`                   | The line `GCP_DEPLOYER: ...` of step 1.2        |

**Step 1.2's output is gone:** run step 1.2 again, or read the values with the commands in [The secrets](runbook_part_b_deployment.md#12-the-secrets) of the deployment runbook.

Next: [deployment from GitHub Actions](runbook_part_b_deployment.md), which creates the GitHub environment and its secrets and starts a run.

<br>

## 4. Remove Part A

Part A stays when Part B is destroyed: Part B's `terraform destroy` removes only the resources in its own state, and the script created Part A with `gcloud`. Remove Part A only when the whole project is finished. It cannot be undone after 30 days, and the project ID can never be used again.

Set `PROJECT_ID` and `BILLING_ACCOUNT` first, as in [Before you start](#before-you-start).

### 4.1 Destroy Part B

Run the [Destroy workflow](runbook_part_b_deployment.md#3-run-the-destroy-workflow) if Part B is still deployed. If it fails, follow [part 5](runbook_part_b_deployment.md#5-when-a-run-fails) of the GitHub Actions deployment runbook first. Part B's state lives in Part A's bucket, so do this while the state still exists.

### 4.2 Delete the budget

The budget belongs to the billing account, not to the project, so deleting the project leaves it in place. Delete it before the project: the budget commands use the project as their billing project (`--billing-project`).

```bash
BUDGET="$(gcloud billing budgets list --billing-account="$BILLING_ACCOUNT" --billing-project="$PROJECT_ID" \
  --filter="displayName=$PROJECT_ID-budget" --format="value(name)")"
echo "$BUDGET"
gcloud billing budgets delete "$BUDGET" --billing-project="$PROJECT_ID"
```

Expected: `echo` prints `billingAccounts/YOUR_BILLING_ACCOUNT_ID/budgets/...`, then the delete succeeds. The check of step 2.2 no longer prints `YOUR_PROJECT_ID-budget`.

If `echo` prints nothing, the budget is already gone; skip the delete.

### 4.3 Delete the project

```bash
gcloud projects delete "$PROJECT_ID"
```

Expected: it asks for confirmation; answer `Y`. Then `gcloud projects describe "$PROJECT_ID"` shows `lifecycleState: DELETE_REQUESTED`.

- **What it removes:** everything in the project, including the state bucket, the enabled APIs, the service agent's role, element 7 and the 2 objects that Cloud Run functions created outside Terraform (`gcf-v2-sources-*` and `gcf-artifacts`).
- **Billing stops,** and the project's resources stop serving.
- **30 days to change your mind:** until then, `gcloud projects undelete "$PROJECT_ID"` restores the project; after that, Google removes it for good.
- **The GitHub environment `dev`** and its secrets stay on GitHub. Delete them in the repository's **Settings**, **Environments**, if you no longer need them.
