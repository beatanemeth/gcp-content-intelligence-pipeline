#!/usr/bin/env bash
# Part A stand-in: create the platform basics that Part B (the Terraform module)
# expects to exist. In the story, Team A built them; here this script does.
#
# When: once, by hand, before the first terraform init with the real backend.
# It changes the cloud, so it never runs in the simulation or in CI.
#
# Usage, from any folder:
#   PROJECT_ID=<project-id> BILLING_ACCOUNT=<billing-account-id> bootstrap/bootstrap.sh
#
# >>> Addition for GitHub Actions: start
# Addition, only for the deployment from GitHub Actions: steps 7 to 10 create
# the access that the Deploy workflow signs in with (element 7 of Part A).
# When: once, before the first run of the workflow. Not needed for the deployment
# by hand. An existing Part A gets it by running the script again with the repository:
#   PROJECT_ID=<project-id> BILLING_ACCOUNT=<billing-account-id> \
#   GITHUB_REPO=<owner>/<repository> bootstrap/bootstrap.sh
# <<< Addition for GitHub Actions: end
#
# Safe to run again: each step checks whether its result exists, or is a no-op
# when it does (enabling an API, granting a role).
#
# Team B's Owner role comes with creating the project, so no grant is needed.

set -euo pipefail # stop at the first error, an unset variable or a failed pipe

PROJECT_ID="${PROJECT_ID:?Set PROJECT_ID}"
BILLING_ACCOUNT="${BILLING_ACCOUNT:?Set BILLING_ACCOUNT}"
# Optional: the only repository whose GitHub Actions runs may deploy Part B.
GITHUB_REPO="${GITHUB_REPO:-}"

# A value copied from the runbook unchanged would reach gcloud as an invalid name.
for name in PROJECT_ID BILLING_ACCOUNT GITHUB_REPO; do
    if [[ "${!name}" == *YOUR_* ]]; then
        echo "$name is still the runbook's placeholder ($name=${!name}): set it to your own value." >&2
        exit 1
    fi
done

# The same values as terraform.tfvars and backend.hcl.
REGION="europe-west1"
STATE_BUCKET="${PROJECT_ID}-tfstate"

# In the billing account's currency; the budget only alerts, it never stops spending.
BUDGET_NAME="${PROJECT_ID}-budget"
BUDGET_AMOUNT="10"

# The 10 APIs Part B needs, plus the Billing Budget API for the budget below.
APIS=(
    storage.googleapis.com
    cloudfunctions.googleapis.com
    run.googleapis.com
    cloudbuild.googleapis.com
    artifactregistry.googleapis.com
    eventarc.googleapis.com
    pubsub.googleapis.com
    bigquery.googleapis.com
    iam.googleapis.com
    cloudresourcemanager.googleapis.com
    billingbudgets.googleapis.com
)

# >>> Addition for GitHub Actions: start
# Used only by steps 7 to 10.
# The workflow signs in with Workload Identity Federation: no service account key.
GITHUB_APIS=(
    iamcredentials.googleapis.com
    sts.googleapis.com
)
POOL_ID="github"
PROVIDER_ID="content-pipeline"
DEPLOYER_ID="content-pipeline-deployer"
DEPLOYER="${DEPLOYER_ID}@${PROJECT_ID}.iam.gserviceaccount.com"
# The deployer's roles: what Part B's Terraform creates and the workflow's checks read; not Owner.
DEPLOYER_ROLES=(
    roles/bigquery.admin
    roles/cloudfunctions.developer
    roles/iam.serviceAccountAdmin
    roles/iam.serviceAccountUser
    roles/logging.configWriter
    roles/logging.viewer
    roles/monitoring.alertPolicyEditor
    roles/monitoring.notificationChannelEditor
    roles/resourcemanager.projectIamAdmin
    roles/run.admin
    roles/serviceusage.serviceUsageConsumer
    roles/storage.admin
)
# <<< Addition for GitHub Actions: end

echo "1. Project: $PROJECT_ID"
if ! gcloud projects describe "$PROJECT_ID" >/dev/null 2>&1; then
    gcloud projects create "$PROJECT_ID"
fi

echo "2. Billing link"
if [[ "$(gcloud billing projects describe "$PROJECT_ID" --format='value(billingEnabled)')" != "True" ]]; then
    gcloud billing projects link "$PROJECT_ID" --billing-account="$BILLING_ACCOUNT"
fi

# Before the budget: most APIs need billing, and the budget call needs its API.
echo "3. APIs"
gcloud services enable "${APIS[@]}" --project="$PROJECT_ID"

echo "4. Budget: $BUDGET_AMOUNT per month, alerts at 50, 90 and 100 %"
# Alert emails go to the billing account's administrators and users (the default).
# --billing-project: the budget API is charged to this project, where it is enabled.
if [[ -z "$(gcloud billing budgets list --billing-account="$BILLING_ACCOUNT" \
    --billing-project="$PROJECT_ID" \
    --filter="displayName=$BUDGET_NAME" --format='value(name)')" ]]; then
    gcloud billing budgets create \
        --billing-account="$BILLING_ACCOUNT" \
        --billing-project="$PROJECT_ID" \
        --display-name="$BUDGET_NAME" \
        --budget-amount="$BUDGET_AMOUNT" \
        --calendar-period=month \
        --filter-projects="projects/$PROJECT_ID" \
        --threshold-rule=percent=0.5 \
        --threshold-rule=percent=0.9 \
        --threshold-rule=percent=1.0
fi

echo "5. Terraform state bucket: gs://$STATE_BUCKET"
if ! gcloud storage buckets describe "gs://$STATE_BUCKET" >/dev/null 2>&1; then
    gcloud storage buckets create "gs://$STATE_BUCKET" \
        --project="$PROJECT_ID" \
        --location="$REGION" \
        --uniform-bucket-level-access \
        --public-access-prevention
fi
# Versioning: an older state can be restored if a run corrupts it.
# buckets create has no versioning flag, so it is set here, on every run.
gcloud storage buckets update "gs://$STATE_BUCKET" --versioning

echo "6. Cloud Storage service agent: roles/pubsub.publisher"
# The service agent publishes the bucket's events to Pub/Sub for Eventarc.
# The command prints the agent's email and creates the agent if it does not exist yet.
# Trimmed: stray whitespace in the email makes the member invalid.
STORAGE_AGENT="$(gcloud storage service-agent --project="$PROJECT_ID" | tr -d '[:space:]')"
gcloud projects add-iam-policy-binding "$PROJECT_ID" \
    --member="serviceAccount:$STORAGE_AGENT" \
    --role="roles/pubsub.publisher" \
    --condition=None >/dev/null

DONE_MESSAGE="Done. Part A is ready for Part B: the Terraform foundation (step 3 of the plan)."

# >>> Addition for GitHub Actions: start
# Steps 7 to 10, only when GITHUB_REPO is set.
if [[ -z "$GITHUB_REPO" ]]; then
    echo "Steps 7 to 10 skipped: GITHUB_REPO is not set (deployment by hand only)."
    echo "$DONE_MESSAGE"
    exit 0
fi

echo "7. GitHub Actions sign-in: APIs and workload identity pool $POOL_ID"
gcloud services enable "${GITHUB_APIS[@]}" --project="$PROJECT_ID"
if ! gcloud iam workload-identity-pools describe "$POOL_ID" \
    --project="$PROJECT_ID" --location=global >/dev/null 2>&1; then
    gcloud iam workload-identity-pools create "$POOL_ID" \
        --project="$PROJECT_ID" \
        --location=global \
        --display-name="GitHub Actions"
fi

echo "8. GitHub provider: $GITHUB_REPO, any branch"
# The condition decides which GitHub tokens the pool accepts at all: this repository's.
# Any branch, so a changed workflow can be tried before its merge; only people with
# write access can start a run.
PROVIDER_CONDITION="assertion.repository == '$GITHUB_REPO'"
if ! gcloud iam workload-identity-pools providers describe "$PROVIDER_ID" \
    --project="$PROJECT_ID" --location=global --workload-identity-pool="$POOL_ID" >/dev/null 2>&1; then
    gcloud iam workload-identity-pools providers create-oidc "$PROVIDER_ID" \
        --project="$PROJECT_ID" \
        --location=global \
        --workload-identity-pool="$POOL_ID" \
        --issuer-uri="https://token.actions.githubusercontent.com" \
        --attribute-mapping="google.subject=assertion.sub,attribute.repository=assertion.repository" \
        --attribute-condition="$PROVIDER_CONDITION"
else
    # Set on every run, as the state bucket's versioning: an existing provider gets a changed condition.
    gcloud iam workload-identity-pools providers update-oidc "$PROVIDER_ID" \
        --project="$PROJECT_ID" \
        --location=global \
        --workload-identity-pool="$POOL_ID" \
        --attribute-condition="$PROVIDER_CONDITION" >/dev/null
fi

echo "9. Deployer service account: $DEPLOYER"
if ! gcloud iam service-accounts describe "$DEPLOYER" --project="$PROJECT_ID" >/dev/null 2>&1; then
    gcloud iam service-accounts create "$DEPLOYER_ID" \
        --project="$PROJECT_ID" \
        --display-name="Deploys Part B from GitHub Actions"
fi
for role in "${DEPLOYER_ROLES[@]}"; do
    gcloud projects add-iam-policy-binding "$PROJECT_ID" \
        --member="serviceAccount:$DEPLOYER" \
        --role="$role" \
        --condition=None >/dev/null
done

echo "10. $GITHUB_REPO may act as the deployer"
# The binding decides which accepted tokens may act as the deployer: only this repository's.
POOL_NAME="$(gcloud iam workload-identity-pools describe "$POOL_ID" \
    --project="$PROJECT_ID" --location=global --format='value(name)')"
gcloud iam service-accounts add-iam-policy-binding "$DEPLOYER" \
    --project="$PROJECT_ID" \
    --role="roles/iam.workloadIdentityUser" \
    --member="principalSet://iam.googleapis.com/$POOL_NAME/attribute.repository/$GITHUB_REPO" \
    --condition=None >/dev/null

# The 2 values the workflow needs, as GitHub secrets (docs/deployment/github_actions/runbook_part_a_platform_setup.md, step 1.2).
echo "GCP_WORKLOAD_IDENTITY_PROVIDER: $POOL_NAME/providers/$PROVIDER_ID"
echo "GCP_DEPLOYER: $DEPLOYER"
# <<< Addition for GitHub Actions: end

echo "$DONE_MESSAGE"
