# The zip is built on the machine that runs plan; .build/ is git-ignored.
data "archive_file" "function" {
  type        = "zip"
  source_dir  = "${path.module}/../../../function"
  output_path = "${path.root}/.build/function.zip"
  excludes    = ["**/__pycache__/**"]
}

# The hash in the name gives changed code a new object, so the function rebuilds.
resource "google_storage_bucket_object" "function_source" {
  name   = "function-${data.archive_file.function.output_md5}.zip"
  bucket = google_storage_bucket.source.name
  source = data.archive_file.function.output_path
}

# A new IAM grant takes about 2 minutes to work, often more: without the wait, the
# build of a fresh deployment fails on the gcf-v2-sources bucket.
resource "time_sleep" "iam_propagation" {
  create_duration = "120s"

  depends_on = [
    google_project_iam_member.pipeline,
    google_project_iam_member.build_source_reader,
  ]
}

resource "google_cloudfunctions2_function" "processor" {
  name     = "${local.name_prefix}-processor"
  project  = var.project_id
  location = var.region

  build_config {
    runtime     = "python314"
    entry_point = "handle_event"
    # The full resource name, not the email.
    service_account = google_service_account.pipeline["build"].id

    source {
      storage_source {
        bucket = google_storage_bucket.source.name
        object = google_storage_bucket_object.function_source.name
      }
    }
  }

  service_config {
    # A cost cap: events over the limit wait and are retried.
    max_instance_count = 2
    min_instance_count = 0
    # Eventarc calls from inside Google; nothing outside may call the function.
    ingress_settings = "ALLOW_INTERNAL_ONLY"
    # The function waits for its load and query jobs; the default is 60 seconds.
    timeout_seconds       = 300
    service_account_email = google_service_account.pipeline["runtime"].email

    environment_variables = {
      BQ_LOCATION     = google_bigquery_dataset.layer["staging"].location
      STAGING_DATASET = google_bigquery_dataset.layer["staging"].dataset_id
    }
  }

  # Every object in the bucket sends an event, processed/ included; the code acts only on _READY.
  event_trigger {
    event_type     = "google.cloud.storage.object.v1.finalized"
    trigger_region = var.region
    # The code drops events older than 15 minutes, which ends the retries.
    retry_policy          = "RETRY_POLICY_RETRY"
    service_account_email = google_service_account.pipeline["trigger"].email

    event_filters {
      attribute = "bucket"
      value     = google_storage_bucket.data.name
    }
  }

  # The build needs its grants in effect first, and the function does not reference them.
  depends_on = [time_sleep.iam_propagation]
}

# Granted on the function's Cloud Run service, which exists only after the function.
resource "google_cloud_run_v2_service_iam_member" "trigger_invoker" {
  project  = var.project_id
  location = var.region
  name     = google_cloudfunctions2_function.processor.service_config[0].service
  role     = "roles/run.invoker"
  member   = google_service_account.pipeline["trigger"].member
}
