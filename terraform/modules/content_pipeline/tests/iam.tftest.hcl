# No real calls to GCP: the mock provider returns fake values.
mock_provider "google" {
  source = "./tests/mocks"
}

# The real time_sleep would wait 120 seconds in every apply run.
mock_provider "time" {}

# A valid member per account: the provider checks the format, and the test must
# tell the accounts apart.
override_resource {
  target = google_service_account.pipeline["build"]
  values = { member = "serviceAccount:build@test-project.iam.gserviceaccount.com" }
}

override_resource {
  target = google_service_account.pipeline["trigger"]
  values = { member = "serviceAccount:trigger@test-project.iam.gserviceaccount.com" }
}

override_resource {
  target = google_service_account.pipeline["runtime"]
  values = { member = "serviceAccount:runtime@test-project.iam.gserviceaccount.com" }
}

variables {
  alert_email      = "alerts@example.com"
  article_author   = "Dr. Lorem Ipsum"
  article_base_url = "https://example.com"
  environment      = "test"
  project_id       = "test-project"
  region           = "europe-west1"
}

run "service_accounts" {
  command = plan

  assert {
    condition = toset([for sa in google_service_account.pipeline : sa.account_id]) == toset([
      "content-pipeline-test-build",
      "content-pipeline-test-trigger",
      "content-pipeline-test-runtime",
    ])
    error_message = "The service accounts must be content-pipeline-<env>- plus build, trigger and runtime."
  }
}

# The longest valid name, content-pipeline-abcde-runtime, has exactly 30 characters.
run "environment_too_long" {
  command = plan

  variables {
    environment = "staging"
  }

  expect_failures = [var.environment]
}

# apply, not plan: the condition holds the source bucket's name, whose suffix exists only after creation.
run "grants" {
  command = apply

  # "<role> <scope> <account>": any extra, missing or swapped grant fails.
  assert {
    condition = toset(concat(
      [for g in google_project_iam_member.pipeline : "${g.role} project ${g.member}"],
      [
        "${google_project_iam_member.build_source_reader.role} project ${google_project_iam_member.build_source_reader.member}",
        "${google_storage_bucket_iam_member.runtime_data.role} ${google_storage_bucket_iam_member.runtime_data.bucket} ${google_storage_bucket_iam_member.runtime_data.member}",
        "${google_bigquery_dataset_iam_member.runtime_staging.role} ${google_bigquery_dataset_iam_member.runtime_staging.dataset_id} ${google_bigquery_dataset_iam_member.runtime_staging.member}",
      ],
      )) == toset([
      "roles/artifactregistry.writer project serviceAccount:build@test-project.iam.gserviceaccount.com",
      "roles/logging.logWriter project serviceAccount:build@test-project.iam.gserviceaccount.com",
      "roles/storage.objectViewer project serviceAccount:build@test-project.iam.gserviceaccount.com",
      "roles/eventarc.eventReceiver project serviceAccount:trigger@test-project.iam.gserviceaccount.com",
      "roles/bigquery.jobUser project serviceAccount:runtime@test-project.iam.gserviceaccount.com",
      "roles/storage.objectUser ${google_storage_bucket.data.name} serviceAccount:runtime@test-project.iam.gserviceaccount.com",
      "roles/bigquery.dataEditor content_pipeline_test_staging serviceAccount:runtime@test-project.iam.gserviceaccount.com",
    ])
    error_message = "Exactly the 7 grants, each to its own account on its own scope."
  }

  assert {
    condition = alltrue([
      for prefix in [
        "projects/_/buckets/gcf-v2-sources-",
        "projects/_/buckets/${google_storage_bucket.source.name}/",
      ] : strcontains(one(google_project_iam_member.build_source_reader.condition).expression, "\"${prefix}\"")
    ])
    error_message = "The build condition must allow gcf-v2-sources- and the source bucket, with its trailing /."
  }
}
