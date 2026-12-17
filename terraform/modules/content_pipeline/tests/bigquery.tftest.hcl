# No real calls to GCP: the mock provider returns fake values.
mock_provider "google" {
  source = "./tests/mocks"
}

# The real time_sleep would wait 120 seconds in every apply run.
mock_provider "time" {}

variables {
  alert_email = "alerts@example.com"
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

run "staging_tables" {
  command = plan

  assert {
    condition = toset([for t in google_bigquery_table.staging : t.table_id]) == toset([
      "article_categories",
      "articles",
      "blog_categories",
      "blog_posts",
      "blog_tags",
      "members",
    ])
    error_message = "There must be one staging table per export file."
  }

  assert {
    condition = alltrue([
      for t in google_bigquery_table.staging :
      t.dataset_id == "content_pipeline_test_staging"
    ])
    error_message = "Every staging table must be in the staging dataset."
  }

  # Each table must read its own schema file, not another table's.
  assert {
    condition = alltrue([
      for name, t in google_bigquery_table.staging :
      t.schema == file("schemas/${name}.json")
    ])
    error_message = "Every staging table must use schemas/<table>.json."
  }
}
