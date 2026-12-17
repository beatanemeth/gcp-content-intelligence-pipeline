locals {
  # One identity per job, so each gets only the roles its job needs.
  service_accounts = {
    build   = "Content pipeline: function build"
    trigger = "Content pipeline: event trigger"
    runtime = "Content pipeline: function runtime"
  }
}

resource "google_service_account" "pipeline" {
  for_each = local.service_accounts

  account_id   = "${local.name_prefix}-${each.key}"
  display_name = "${each.value} (${var.environment})"
  project      = var.project_id
}

# *_iam_member only: the binding and policy resources would overwrite grants made
# outside Part B, such as Part A's grant to the Cloud Storage service agent.

resource "google_storage_bucket_iam_member" "runtime_data" {
  bucket = google_storage_bucket.data.name
  # objectUser, not objectCreator: overwriting a file in processed/ needs delete.
  role   = "roles/storage.objectUser"
  member = google_service_account.pipeline["runtime"].member
}

resource "google_bigquery_dataset_iam_member" "runtime_staging" {
  project    = var.project_id
  dataset_id = google_bigquery_dataset.layer["staging"].dataset_id
  role       = "roles/bigquery.dataEditor"
  member     = google_service_account.pipeline["runtime"].member
}

locals {
  # These roles have no bucket or dataset scope: jobs, logs and the event receiver
  # belong to the project, and Google creates the gcf-artifacts repository on first deploy.
  project_roles = {
    build_artifact_writer = {
      account = "build"
      role    = "roles/artifactregistry.writer"
    }
    build_log_writer = {
      account = "build"
      role    = "roles/logging.logWriter"
    }
    trigger_event_receiver = {
      account = "trigger"
      role    = "roles/eventarc.eventReceiver"
    }
    runtime_job_user = {
      account = "runtime"
      role    = "roles/bigquery.jobUser"
    }
  }
}

resource "google_project_iam_member" "pipeline" {
  for_each = local.project_roles

  project = var.project_id
  role    = each.value.role
  member  = google_service_account.pipeline[each.value.account].member
}

# Google creates the gcf-v2-sources bucket on first deploy, so the grant is on the
# project, narrowed by a condition to that bucket and the source bucket.
resource "google_project_iam_member" "build_source_reader" {
  project = var.project_id
  role    = "roles/storage.objectViewer"
  member  = google_service_account.pipeline["build"].member

  # The trailing / stops a bucket whose name only starts the same from matching.
  condition {
    title       = "${local.name_prefix}-build-source-buckets"
    description = "Read objects in the function's source buckets only."
    expression  = <<-EOT
      resource.name.startsWith("projects/_/buckets/gcf-v2-sources-") ||
      resource.name.startsWith("projects/_/buckets/${google_storage_bucket.source.name}/")
    EOT
  }
}
