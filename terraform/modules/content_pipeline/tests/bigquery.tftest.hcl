# No real calls to GCP: the mock provider returns fake values.
mock_provider "google" {}

variables {
  environment = "test"
  project_id  = "test-project"
  region      = "europe-west1"
}

run "datasets" {
  command = plan

  assert {
    condition = toset([for d in google_bigquery_dataset.layer : d.dataset_id]) == toset([
      "content_pipeline_test_staging",
      "content_pipeline_test_cleaned",
      "content_pipeline_test_analysis",
    ])
    error_message = "The datasets must be content_pipeline_<env>_ plus staging, cleaned and analysis."
  }
}
