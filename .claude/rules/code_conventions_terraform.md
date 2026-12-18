---
paths:
  - 'terraform/**'
  - '.tflint.hcl'
---

# Rules: Terraform code conventions

These conventions apply to every Terraform file in this repository. The persona, the safety rules and the checks are in `engineer_cloud.md`. The arguments of each resource are in the Terraform Registry.

<br>

## Folders

```text
terraform/
├── envs/
│   └── <env>/                       # where and with which values
│       ├── .terraform.lock.hcl      # committed
│       ├── backend.hcl.example
│       ├── backend.tf
│       ├── main.tf
│       ├── outputs.tf
│       ├── terraform.tfvars.example
│       ├── variables.tf
│       └── versions.tf
└── modules/
    └── <app>/                       # what to build: the resources
        ├── locals.tf                # name_prefix, used by every concern
        ├── outputs.tf
        ├── storage.tf               # one file per concern: bigquery.tf, functions.tf, ...
        ├── tests/
        │   ├── mocks/               # <provider>.tfmock.hcl, shared by every test file
        │   └── <concern>.tftest.hcl
        ├── variables.tf
        └── versions.tf
```

- **Resources** go in the module. **State, provider and values** go in the environment.
- **`<env>`** is the name of the environment: `dev`, `staging`, `prod` or any other.

<br>

## Files

| File               | Holds                                                                                                              |
| ------------------ | ------------------------------------------------------------------------------------------------------------------ |
| **`versions.tf`**  | `terraform { required_version, required_providers }`; not `terraform.tf`                                           |
| **`backend.tf`**   | `terraform { backend "gcs" { prefix = "..." } }`; the environment only                                             |
| **`main.tf`**      | In an environment: the `provider` block and the module call; `providers.tf` only for several providers or aliases  |
| **`variables.tf`** | Every `variable`, alphabetical                                                                                     |
| **`outputs.tf`**   | Every `output`, alphabetical                                                                                       |
| **`<concern>.tf`** | The resources of one concern; no `main.tf` in a module unless shared resources need one                            |
| **`locals.tf`**    | Only when several files use the same `locals`, such as `name_prefix`; otherwise at the top of the file             |
| **`README.md`**    | In a module, only when it is useful: inputs, outputs, an example call                                              |

- **File names:** lowercase, words separated by underscores.
- **`.example` files:** copy each one without `.example` and fill in the values; never commit the copies. Terraform reads `terraform.tfvars` by itself, and `terraform init -backend-config=backend.hcl` reads the backend file.

<br>

## Names

| Name                                 | Rule                                                  | Example                          |
| ------------------------------------ | ----------------------------------------------------- | -------------------------------- |
| **Resource name** (second label)     | A noun, underscores, never the resource type again    | `google_bigquery_dataset.raw`    |
| **Variable, output, module**         | Nouns, underscores; the module folder and label match | `project_id`, `pipeline`         |
| **Cloud name** (the `name` argument) | The provider's naming rules; `<app>-<env>-` as prefix | `pipeline-dev-raw`               |

For the **resource name** (second label), **name the role the resource plays, not what it is**:

- **Singular:** `web_server`, not `web_servers`.
- **Several of one type:** names that say the difference: `raw` and `cleaned`, not `bucket1` and `bucket2`.
- **The only one of its type in the module:** `main`, or a noun that says more, such as `app`.
- **No environment or region:** `web_server`, not `web_server_dev`; every environment uses the same module.
- **Renaming a deployed resource:** add a `moved` block; without it, Terraform destroys the resource and creates a new one.

The **cloud name** gets its prefix from one place, `locals.tf` in the module:

```hcl
# envs/dev/main.tf: the environment passes its own name
module "pipeline" {
  source = "../../modules/pipeline"

  environment = "dev"
}

# modules/pipeline/variables.tf
variable "environment" {
  type        = string
  description = "The environment, used in the cloud names, such as dev, staging or prod."
}

# modules/pipeline/locals.tf
locals {
  name_prefix = "pipeline-${var.environment}"
}

# modules/pipeline/storage.tf
resource "google_storage_bucket" "raw" {
  name = "${local.name_prefix}-raw" # pipeline-dev-raw
  # ...
}
```

- **Every cloud name starts with `local.name_prefix`:** never write the app or the environment in a `name` by hand.
- **Set the prefix before the first `apply`:** for many resources, a new cloud name makes Terraform destroy the resource and create a new one.
- **A name GCP holds after deletion:** add a `random_id` suffix, so a new resource gets a free name: `${local.name_prefix}-raw-${random_id.raw_suffix.hex}`.

<br>

## Order inside a block

```hcl
resource "google_cloudfunctions2_function" "loader" {
  count = 1                     # 1. count or for_each (only if needed)

  name     = local.name_prefix  # 2. arguments, = aligned by terraform fmt
  location = var.region

  build_config { ... }          # 3. nested blocks

  lifecycle { ... }             # 4. lifecycle (only if needed)

  depends_on = [...]            # 5. depends_on, last
}
```

- **Blank lines:** one between the groups.
- **Order in a `variable` block:** `type`, `description`, `default`, `sensitive`, `validation`.
- **Order in an `output` block:** `description`, `value`, `sensitive`.

<br>

## Code style

- **Use a reference instead of typing a name again:** `google_storage_bucket.raw.name`. Terraform then also knows which resource to create first.
- **Comments:** start with `#`, take one or two lines and say why, not what.
- **Formatting:** run `terraform fmt`; never align by hand.

<br>

## Variables and outputs

A **variable** is a value that goes in; an **output** is a value that comes out.

- **Describe all of them:** a variable has a `type` and a `description`; an output has a `description`.
- **Add a variable only for a value that changes** between environments or deployments, such as `environment` or `region`. Write a fixed value directly in the module.
- **No `default` in a module:** if the environment forgets a value, Terraform stops with an error instead of using a hidden value. An environment can have defaults, such as `region`.
- **Add a `validation` block only when the `type` is not enough,** for example to reject a bucket location outside the allowed regions.
- **Repeat a module output in the environment** when you need to see it, such as a bucket name. Terraform prints only the outputs of the environment, not those of its modules.

<br>

## Secrets

- **Never write a secret in a variable or a `.tfvars` file:** let Terraform generate it.
- **Keep it out of the state if you can:** use the ephemeral `random_password` with a write-only argument, such as `password_wo` (Terraform 1.11 or newer).
- **Otherwise, protect the state:** the normal `random_password` resource saves the password there as readable text, so limit who can read the state.
- **Add `sensitive = true` to an output that holds a secret:** it hides the value in the terminal, but not in the state.

<br>

## Versions

`versions.tf` sets a constraint for Terraform and for every provider:

| Where           | Constraint                 | Why                                                                 |
| --------------- | -------------------------- | ------------------------------------------------------------------- |
| **Environment** | `~>`, for example `~> 8.0` | It allows newer 8.x releases, but not 9.0, which can break the code |
| **Module**      | `>=`, for example `>= 8.0` | It sets only the minimum version; the environment decides the rest  |

- **The exact provider versions** are in the environment's `.terraform.lock.hcl`: commit this file.
- **Upgrade on purpose:** run `terraform init -upgrade`, review the change to the lock file and commit it.

<br>

## Tests

Test your own decisions, not Terraform itself:

- **Test:** the names built from `name_prefix`, the security rules (such as who can read a bucket or a dataset), the links between resources that could be swapped and the `validation` blocks.
- **Do not test** that an argument has the value typed in the same block: the test would only repeat the code.
- **Always use `mock_provider`:** without it, `terraform test` creates real resources, which can cost money.
- **Use `command = plan`.** Use `command = apply` only for a value that exists after creation, such as an ID; with `mock_provider`, it is a fake value.

```hcl
# modules/pipeline/tests/storage.tftest.hcl
mock_provider "google" {
  source = "./tests/mocks"
}

variables {
  environment = "test"
}

run "names" {
  command = plan

  assert {
    condition     = google_storage_bucket.raw.name == "pipeline-test-raw"
    error_message = "The name must start with <app>-<env>-."
  }
}
```

Run the tests in the module folder:

```bash
terraform init -backend=false   # once: downloads the providers
terraform test
```

<br>

## TFLint

One `.tflint.hcl` in the repository root covers every Terraform folder:

| Block                                                                          | Setting                                                           | Purpose                                                                                                                    |
| ------------------------------------------------------------------------------ | ----------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------- |
| `plugin "terraform"`                                                           | `preset = "recommended"`, a pinned `version`                      | The core Terraform rules                                                                                                   |
| `plugin "google"`                                                              | A pinned `version`; `deep_check = false`                          | The provider's rules, without calls to its APIs: the checks stay offline                                                   |
| `rule "terraform_naming_convention"`                                           | `enabled = true`                                                  | Names are in `snake_case`; check the other rules for names by eye                                                          |
| `rule "terraform_documented_variables"`, `rule "terraform_documented_outputs"` | `enabled = true`                                                  | Every variable and output has a `description`                                                                              |

```bash
tflint --init --config "$(pwd)/.tflint.hcl"        # once: installs the pinned plugins
tflint --recursive --config "$(pwd)/.tflint.hcl"   # full path: one config for every folder
```

- **The config by full path:** a relative `--config` path is looked up in each folder, not in the root.
