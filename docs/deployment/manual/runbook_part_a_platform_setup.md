# Runbook: manual deployment, platform set-up (Part A)

> The commands that create the platform the pipeline (Part B) is deployed into: the GCP project and the resources around it. In the [story](../../planning/cloud_story.md), Team A builds this platform; here `bootstrap/bootstrap.sh` stands in for Team A. The commands change a real GCP project; run them by hand, never in CI.
>
> **Runbooks, in order:** platform set-up (this runbook), then [manual deployment](runbook_part_b_deployment.md) or its [recorded version](runbook_part_b_deployment_recorded.md). The deployment from GitHub Actions has its own runbooks in [github_actions/](../github_actions/).

| Part                                             | When                                    | Cost                               |
| ------------------------------------------------ | --------------------------------------- | ---------------------------------- |
| [Before you start](#before-you-start)            | Once                                    | None                               |
| [1. Create Part A](#1-create-part-a)             | Once, before Part B's first deployment  | None; the budget only sends alerts |
| [2. Check the result](#2-check-the-result)       | After part 1                            | None                               |
| [3. Hand over to Part B](#3-hand-over-to-part-b) | After part 2                            | None                               |
| [4. Remove Part A](#4-remove-part-a)             | Only when the whole project is finished | Stops every cost of the project    |

<br>

## What Part A is

| # | Element                                                      | Why Part B needs it                                                   |
| - | ------------------------------------------------------------ | --------------------------------------------------------------------- |
| 1 | **Project** with billing linked                              | Every resource, permission and cost belongs to a project              |
| 2 | **Your `Owner` role** on the project                         | It allows you to create Part B's resources                            |
| 3 | **Budget:** 10 a month, alerts at 50 %, 90 % and 100 %       | It warns by email when spending grows                                 |
| 4 | **Terraform state bucket:** `YOUR_PROJECT_ID-tfstate`        | Part B's Terraform records what it built in this bucket               |
| 5 | **APIs:** the 10 that Part B uses and the Billing Budget API | GCP allows a service only after its API is enabled in the project     |
| 6 | **Cloud Storage service agent:** `roles/pubsub.publisher`    | Cloud Storage publishes the "new file" events that start the function |

The reasons behind each element are in [cloud_story.md](../../planning/cloud_story.md#part-a-elements). The deployment from GitHub Actions adds element 7, GitHub Actions access; its [platform set-up](../github_actions/runbook_part_a_platform_setup.md) creates it.

<br>

## Before you start

**_Everything in this runbook runs in a terminal on your laptop, except a new billing account_**: Google creates one only in the browser, because it needs a payment method. If you have no billing account yet, create it in the [Google Cloud console](https://console.cloud.google.com/billing) (**Billing**, then **Create account**), then come back to the terminal.

- **Folder:** every command runs in the **repository root**.
- **Tools:** the [Google Cloud CLI](https://docs.cloud.google.com/sdk/docs/install), which holds `gcloud`. Check it with `gcloud --version`.
- **Your values in capitals:** a word such as `YOUR_PROJECT_ID` stands for your own value. Replace the whole word, and type no `<` or `>`: bash reads them as redirections. `bootstrap/bootstrap.sh` stops before any change if a value still holds `YOUR_`.
- **Billing account:** you can link projects to it (Billing Account Administrator or User).
- **Project ID:** a new ID, 6 to 30 characters: lowercase letters, digits and hyphens, starting with a letter. A **project ID** is _global and permanent_: no other project can use it, even after this one is deleted. Choose one you can keep.

**Set the two IDs once:** find the billing account's ID in the `ACCOUNT_ID` column of the list, such as `012345-6789AB-CDEF01`, then store both IDs in shell variables:

```bash
gcloud auth login              # the list below needs it
gcloud billing accounts list
PROJECT_ID=YOUR_PROJECT_ID
BILLING_ACCOUNT=YOUR_BILLING_ACCOUNT_ID
echo "$PROJECT_ID $BILLING_ACCOUNT"
```

Expected: your project ID and your billing account's ID. The variables live only in this terminal; in a new terminal, set them again.

<br>

## 1. Create Part A

### 1.1 Log in

```bash
gcloud auth login
```

Expected: `You are now logged in as` and your account.

### 1.2 Run the script

```bash
PROJECT_ID="$PROJECT_ID" BILLING_ACCOUNT="$BILLING_ACCOUNT" bootstrap/bootstrap.sh
```

Expected: one line per element, then `Done.`:

```text
1. Project: YOUR_PROJECT_ID
2. Billing link
3. APIs
4. Budget: 10 per month, alerts at 50, 90 and 100 %
5. Terraform state bucket: gs://YOUR_PROJECT_ID-tfstate
6. Cloud Storage service agent: roles/pubsub.publisher
Steps 7 to 10 skipped: GITHUB_REPO is not set (deployment by hand only).
Done. Part A is ready for Part B: the Terraform foundation (step 3 of the plan).
```

**One script for both deployments:** `bootstrap/bootstrap.sh` also creates Part A for the deployment from GitHub Actions. Without `GITHUB_REPO`, as here, it skips steps 7 to 10, which only the deployment from GitHub Actions needs. Nothing in the script needs to be commented out.

The script stops at the first error. It is safe to run again: each step skips a result that already exists.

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

Expected: among others, the 11 APIs listed in `bootstrap/bootstrap.sh`.

### 2.5 Service agent

```bash
gcloud projects get-iam-policy "$PROJECT_ID" --flatten="bindings[].members" \
  --filter="bindings.role=roles/pubsub.publisher" --format="value(bindings.members)"
```

Expected: `serviceAccount:service-YOUR_PROJECT_NUMBER@gs-project-accounts.iam.gserviceaccount.com`.

<br>

## 3. Hand over to Part B

Part B reads Part A's values from 2 git-ignored files in `terraform/envs/dev/`. Step 1.3 of the [manual deployment runbook](runbook_part_b_deployment.md#13-local-values) creates them; fill in these keys:

| File               | Key          | Value                     |
| ------------------ | ------------ | ------------------------- |
| `backend.hcl`      | `bucket`     | `YOUR_PROJECT_ID-tfstate` |
| `terraform.tfvars` | `project_id` | `YOUR_PROJECT_ID`         |

Next: [manual deployment](runbook_part_b_deployment.md), or its [recorded version](runbook_part_b_deployment_recorded.md).

<br>

## 4. Remove Part A

Part A stays when Part B is destroyed: Part B's `terraform destroy` removes only the resources in its own state, and the script created Part A with `gcloud`. Remove Part A only when the whole project is finished. It cannot be undone after 30 days, and the project ID can never be used again.

Set `PROJECT_ID` and `BILLING_ACCOUNT` first, as in [Before you start](#before-you-start).

### 4.1 Destroy Part B

Follow part 5 of the [manual deployment runbook](runbook_part_b_deployment.md#5-remove-everything). Part B's state lives in Part A's bucket, so do this first, while the state still exists.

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

- **What it removes:** everything in the project, including the state bucket, the enabled APIs, the service agent's role, element 7 if the [GitHub Actions platform set-up](../github_actions/runbook_part_a_platform_setup.md) created it, and the 2 objects that Cloud Run functions created outside Terraform (`gcf-v2-sources-*` and `gcf-artifacts`).
- **Billing stops,** and the project's resources stop serving.
- **30 days to change your mind:** until then, `gcloud projects undelete "$PROJECT_ID"` restores the project; after that, Google removes it for good.
