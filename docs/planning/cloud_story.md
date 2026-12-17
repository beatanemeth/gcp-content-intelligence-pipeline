# Story overview: cloud setup

The story behind the project, the setup of Part A, and the access Team A grants to Team B.

**Scope:** Part A is not built in this project. It exists as a story; a stand-in script creates its elements for the demo.

<br>

## The story

A company runs its cloud work on GCP. Two teams share one project.

| Team       | Owns                             | Builds it with | Lifetime                        |
| ---------- | -------------------------------- | -------------- | ------------------------------- |
| **Team A** | **Part A:** the platform         | Terraform      | Created once, kept              |
| **Team B** | **Part B:** the content pipeline | Terraform      | Created and destroyed as needed |

- **The maintainer is Team B only.** Team A is other people: the platform team.
- **Team B asks; Team A grants.** Team B states what the pipeline needs. Team A creates the shared foundation and grants Team B the access to build on it.
- **Part B is added without changing Part A's code or removing anything from it.** Part B adds a few permissions to the project (for example, the right to start BigQuery jobs) for its own service accounts.
- **Ownership rule:** "Would a second feature need the same thing?" Yes: Part A. No: Part B.
- **Simplest scenario:** one project, one region, one Team B member with `Owner`.

<br>

## Part A: elements

| #   | Element                                                   | Why it is needed                                                                                                                                    |
| --- | --------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1   | **Project** with billing linked and region `europe-west1` | Every resource, permission and cost belongs to a project; billing enables paid services; one region keeps all data in one place (EU data residency) |
| 2   | **Team B's access:** `Owner` on the project               | Team B must be allowed to create Part B's resources (see [Access granted to Team B](#access-granted-to-team-b))                                     |
| 3   | **Budget** with email alerts                              | Cost guard for the project                                                                                                                          |
| 4   | **Terraform state bucket**                                | Terraform records what it built, so it can update or delete it later                                                                                |
| 5   | **APIs** enabled                                          | Each GCP service must be enabled in the project before use                                                                                          |
| 6   | **Cloud Storage service agent:** `roles/pubsub.publisher` | Cloud Storage can publish "new file" events; any file-triggered feature needs it                                                                    |

**Left out:**

- **Organisation and folders:** they group many projects; one project needs neither.
- **VPC network:** serverless services (Cloud Run functions, BigQuery) need no network of their own.
- **Groups:** access is granted to Team B's member directly; a Google group would be the production choice.
- **Separate development and production projects:** one deployment.

<br>

## Part A: how Team A built it (story)

Team A built Part A with its own Terraform root configuration, separate from Part B's. Its code is not part of this project.

| Element            | Terraform resource                                                           | Key settings                                                         |
| ------------------ | ---------------------------------------------------------------------------- | -------------------------------------------------------------------- |
| 1. Project         | `google_project`                                                             | Project ID, billing account; no organisation or folder               |
| 2. Team B's access | `google_project_iam_member`                                                  | `roles/owner` for Team B's member                                    |
| 3. Budget          | `google_billing_budget`                                                      | Small monthly amount; email alerts at 50 %, 90 % and 100 %           |
| 4. State bucket    | `google_storage_bucket`                                                      | Versioning on, uniform bucket-level access, public access prevention |
| 5. APIs            | `google_project_service`, one per API (`for_each`)                           | The APIs the pipeline needs, plus the Billing Budget API             |
| 6. Service agent   | `data "google_storage_project_service_account"`, `google_project_iam_member` | `roles/pubsub.publisher` for the agent's email                       |

- **Region:** a variable in Part A (`europe-west1`), passed to Team B as a value. Without an organisation, no policy can enforce it; it is an agreement.
- **Budget alerts:** sent to the billing account's administrators, which is Team A.
- **Part A's own state:** Terraform needs a state bucket before it creates anything, and Part A creates that bucket. Team A applied first with local state, then moved the state into the new bucket (`terraform init -migrate-state`, prefix `platform`). Part B stores its state in the same bucket under its own prefix, `content-pipeline`.

### Handover to Team B

| Value             | Used by Team B for                |
| ----------------- | --------------------------------- |
| Project ID        | `terraform.tfvars` (`project_id`) |
| Region            | `terraform.tfvars` (`region`)     |
| State bucket name | `backend.hcl` (`bucket`)          |
| `Owner` role      | Deploying and running Part B      |

The handover values are outputs of Part A's root configuration.

<br>

## Access granted to Team B

Team A grants Team B's member `Owner` on the project.

- **Why `Owner`:** the simplest grant. One role covers every Part B resource (buckets, function, BigQuery, service accounts, role grants) and every runbook task (upload, `bq load`, queries, logs).
- **Trade-off:** `Owner` also lets Team B change or delete Part A's elements. The contract holds by agreement, not by permission.
- **Production alternative:** predefined roles per service instead of `Owner` (for example Storage Admin, BigQuery Admin, Cloud Functions Developer, Service Account Admin and User, Project IAM Admin), granted to a Google group.

<br>

## In practice: the stand-in

Part A is out of scope, but Part B needs its elements to exist in GCP. A stand-in script creates them once, outside the story.

| Topic              | Story              | Demo                                                                   |
| ------------------ | ------------------ | ---------------------------------------------------------------------- |
| Who creates Part A | Team A             | The maintainer, once, with the stand-in                                |
| Tool               | Team A's Terraform | `bootstrap/bootstrap.sh` (`gcloud`)                                    |
| Result             | The 6 elements     | The same 6 elements                                                    |
| Team B's access    | `Owner`            | `Owner`, which comes with creating the project; no grant in the script |

- **Why a script and not Terraform:** Part A is not in scope; the stand-in only has to produce its result. A script needs no state and no state migration.
- **Story and demo match:** Team B holds `Owner` in both, so the README needs no note about an access gap.

<br>

## Addition: deployment from GitHub Actions

Team B asks to deploy Part B from a GitHub Actions workflow as well as by hand. Team A adds element 7 to Part A. Elements 1 to 6 do not change.

- **Why Part A:** the workflow needs an identity in GCP before Part B exists, and Part B cannot create the identity that deploys it. A second feature's repository would reuse the pool (the ownership rule).
- **Why no key:** a service account key is a long-lived secret that can leak. With Workload Identity Federation, each run gets a short-lived GitHub token and exchanges it for GCP credentials.
- **Why any branch:** one maintainer, one short-lived `dev` environment and dummy data, with no production to protect. Trying a changed workflow before its merge is worth more here than a branch rule. A team would restrict deployment to `main` (the provider's condition and the environment's deployment branches) and add required reviewers.

### Element 7: GitHub Actions access

| Part                         | Terraform resource                                                  | Key settings                                                                 |
| ---------------------------- | ------------------------------------------------------------------- | ---------------------------------------------------------------------------- |
| **Workload identity pool**   | `google_iam_workload_identity_pool`                                 | Holds the identities from outside Google Cloud                                |
| **GitHub provider**          | `google_iam_workload_identity_pool_provider`                        | Trusts GitHub's OIDC issuer; accepts only Team B's repository, from any branch |
| **Deployer service account** | `google_service_account`, `google_project_iam_member` (one per role) | The identity a workflow run acts as                                          |
| **The repository's right to act as it** | `google_service_account_iam_member`                      | `roles/iam.workloadIdentityUser` for Team B's repository                     |
| **APIs**                     | `google_project_service`                                            | `iamcredentials.googleapis.com` and `sts.googleapis.com`                     |

### The deployer's roles

The deployer gets one predefined role per service that Part B uses, not `Owner`. The roles show what Part B needs.

- **The roles:** BigQuery Admin, Cloud Functions Developer, Cloud Run Admin, Logs Configuration Writer, Logs Viewer, Monitoring Alert Policy Editor, Monitoring Notification Channel Editor, Project IAM Admin, Service Account Admin, Service Account User, Service Usage Consumer and Storage Admin.
- **Logs Configuration Writer:** the alert policy matches log entries, so GCP also creates a logging notification rule for it (`logging.notificationRules.create`). Monitoring Alert Policy Editor does not hold that permission.
- **Trade-off:** Project IAM Admin is needed, because Part B grants project roles to its own service accounts. That role can grant any other role, so the list limits mistakes more than it limits power.

### Handover: 2 new values

| Value                           | Used by Team B for                                                |
| ------------------------------- | ----------------------------------------------------------------- |
| Workload identity provider name | The workflow's sign-in (secret `GCP_WORKLOAD_IDENTITY_PROVIDER`)  |
| Deployer service account email  | The workflow's identity (secret `GCP_DEPLOYER`)                   |

### In practice

`bootstrap/bootstrap.sh` creates element 7 in steps 7 to 10, after the 6 elements of the stand-in, only when it is given the repository (`GITHUB_REPO`). Without it, the project holds the 6 elements and nothing for GitHub Actions.

<br>

## Decisions

- **Team B's access:** `Owner` (simplest).
- **Stand-in:** `bootstrap/bootstrap.sh`, as planned.
- **GitHub Actions access:** Workload Identity Federation through a deployer service account with roles per service; in Part A.
