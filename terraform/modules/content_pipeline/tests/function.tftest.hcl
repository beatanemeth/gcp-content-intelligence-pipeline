# No real calls to GCP: the mock provider returns fake values.
# archive runs on the laptop: it zips function/ and creates nothing in GCP.
mock_provider "google" {
  source = "./tests/mocks"
}

# The real time_sleep would wait 120 seconds in every apply run.
mock_provider "time" {}

# A distinct ID, email and member per account, so a swapped account fails the test.
override_resource {
  target = google_service_account.pipeline["build"]
  values = {
    id     = "projects/test-project/serviceAccounts/build@test-project.iam.gserviceaccount.com"
    email  = "build@test-project.iam.gserviceaccount.com"
    member = "serviceAccount:build@test-project.iam.gserviceaccount.com"
  }
}

override_resource {
  target = google_service_account.pipeline["trigger"]
  values = {
    id     = "projects/test-project/serviceAccounts/trigger@test-project.iam.gserviceaccount.com"
    email  = "trigger@test-project.iam.gserviceaccount.com"
    member = "serviceAccount:trigger@test-project.iam.gserviceaccount.com"
  }
}

override_resource {
  target = google_service_account.pipeline["runtime"]
  values = {
    id     = "projects/test-project/serviceAccounts/runtime@test-project.iam.gserviceaccount.com"
    email  = "runtime@test-project.iam.gserviceaccount.com"
    member = "serviceAccount:runtime@test-project.iam.gserviceaccount.com"
  }
}

variables {
  alert_email      = "alerts@example.com"
  article_author   = "Dr. Lorem Ipsum"
  article_base_url = "https://example.com"
  environment      = "test"
  project_id       = "test-project"
  region           = "europe-west1"
}

# apply, not plan: the bucket names and the account IDs exist only after creation.
run "function" {
  command = apply

  assert {
    condition     = google_cloudfunctions2_function.processor.name == "content-pipeline-test-processor"
    error_message = "The function name must be content-pipeline-<env>-processor."
  }

  assert {
    condition     = can(regex("^function-[0-9a-f]{32}\\.zip$", google_storage_bucket_object.function_source.name))
    error_message = "The source object name must hold the zip's MD5, so changed code rebuilds."
  }

  assert {
    condition = (
      google_storage_bucket_object.function_source.bucket == google_storage_bucket.source.name &&
      one(one(one(google_cloudfunctions2_function.processor.build_config).source).storage_source).bucket == google_storage_bucket.source.name
    )
    error_message = "The code must come from the source bucket, never the data bucket."
  }

  assert {
    condition = (
      one(google_cloudfunctions2_function.processor.build_config).service_account == "projects/test-project/serviceAccounts/build@test-project.iam.gserviceaccount.com" &&
      one(google_cloudfunctions2_function.processor.service_config).service_account_email == "runtime@test-project.iam.gserviceaccount.com" &&
      one(google_cloudfunctions2_function.processor.event_trigger).service_account_email == "trigger@test-project.iam.gserviceaccount.com"
    )
    error_message = "The build, the function and the trigger must each use their own account."
  }

  # The cost cap and the closed ingress are the function's safety limits.
  assert {
    condition = (
      one(google_cloudfunctions2_function.processor.service_config).max_instance_count == 2 &&
      one(google_cloudfunctions2_function.processor.service_config).ingress_settings == "ALLOW_INTERNAL_ONLY"
    )
    error_message = "The function must have at most 2 instances and internal ingress only."
  }

  assert {
    condition = toset([
      for f in one(google_cloudfunctions2_function.processor.event_trigger).event_filters : "${f.attribute}=${f.value}"
    ]) == toset(["bucket=${google_storage_bucket.data.name}"])
    error_message = "The trigger must listen to the data bucket only."
  }

  assert {
    condition = (
      one(google_cloudfunctions2_function.processor.service_config).environment_variables["BQ_LOCATION"] == "europe-west1" &&
      one(google_cloudfunctions2_function.processor.service_config).environment_variables["STAGING_DATASET"] == "content_pipeline_test_staging"
    )
    error_message = "The function must load into the staging dataset, in its location."
  }

  assert {
    condition = (
      google_cloud_run_v2_service_iam_member.trigger_invoker.name == one(google_cloudfunctions2_function.processor.service_config).service &&
      google_cloud_run_v2_service_iam_member.trigger_invoker.role == "roles/run.invoker" &&
      google_cloud_run_v2_service_iam_member.trigger_invoker.member == "serviceAccount:trigger@test-project.iam.gserviceaccount.com"
    )
    error_message = "Only the trigger account may invoke the function's service."
  }
}
