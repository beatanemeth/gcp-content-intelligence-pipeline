# No real calls to GCP: the mock provider returns fake values.
mock_provider "google" {}

variables {
  environment = "test"
  project_id  = "test-project"
  region      = "europe-west1"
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
