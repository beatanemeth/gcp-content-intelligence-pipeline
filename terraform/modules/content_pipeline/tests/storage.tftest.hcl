# No real calls to GCP: the mock provider returns fake values.
# random runs on the laptop and creates nothing in GCP.
mock_provider "google" {
  source = "./tests/mocks"
}

# The real time_sleep would wait 120 seconds in every apply run.
mock_provider "time" {}

variables {
  alert_email      = "alerts@example.com"
  article_author   = "Dr. Lorem Ipsum"
  article_base_url = "https://example.com"
  environment      = "test"
  project_id       = "test-project"
  region           = "europe-west1"
}

# apply, not plan: the random suffix exists only after creation.
run "data_bucket" {
  command = apply

  assert {
    condition     = can(regex("^content-pipeline-test-data-[0-9a-f]{8}$", google_storage_bucket.data.name))
    error_message = "The data bucket name must be content-pipeline-<env>-data-<8 hex digits>."
  }

  assert {
    condition     = google_storage_bucket.data.public_access_prevention == "enforced"
    error_message = "The data bucket must never be public."
  }

  assert {
    condition = anytrue([
      for rule in google_storage_bucket.data.lifecycle_rule :
      one(rule.action).storage_class == "NEARLINE" && one(rule.condition).age == 30
    ])
    error_message = "The data bucket must move objects to NEARLINE after 30 days."
  }
}

run "source_bucket" {
  command = apply

  assert {
    condition     = can(regex("^content-pipeline-test-source-[0-9a-f]{8}$", google_storage_bucket.source.name))
    error_message = "The source bucket name must be content-pipeline-<env>-source-<8 hex digits>."
  }

  assert {
    condition     = google_storage_bucket.source.public_access_prevention == "enforced"
    error_message = "The source bucket must never be public."
  }
}

run "outputs" {
  command = apply

  # The upload script reads this output; the source bucket here would send the raw files to the wrong bucket.
  assert {
    condition     = output.data_bucket_name == google_storage_bucket.data.name
    error_message = "The data_bucket_name output must name the data bucket."
  }
}
