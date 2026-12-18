# No real calls to GCP: the mock provider returns fake values.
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

run "article_base_url_trailing_slash" {
  command = plan

  variables {
    article_base_url = "https://example.com/"
  }

  expect_failures = [var.article_base_url]
}

run "cleaned_articles" {
  command = plan

  assert {
    condition     = google_bigquery_table.cleaned["articles"].dataset_id == "content_pipeline_test_cleaned"
    error_message = "The articles view must be in the cleaned dataset."
  }

  assert {
    condition = alltrue([
      for t in ["articles", "article_categories"] :
      strcontains(google_bigquery_table.cleaned["articles"].view[0].query, "`test-project.content_pipeline_test_staging.${t}`")
    ])
    error_message = "The articles view must read the staging articles and article_categories tables."
  }

  # The configuration values must reach the SQL as quoted literals.
  assert {
    condition = alltrue([
      for v in ["\"Dr. Lorem Ipsum\"", "\"https://example.com\""] :
      strcontains(google_bigquery_table.cleaned["articles"].view[0].query, v)
    ])
    error_message = "The articles view must hold the author and the base URL."
  }
}

run "cleaned_blog_posts" {
  command = plan

  assert {
    condition     = google_bigquery_table.cleaned["blog_posts"].dataset_id == "content_pipeline_test_cleaned"
    error_message = "The blog_posts view must be in the cleaned dataset."
  }

  assert {
    condition = alltrue([
      for t in ["blog_posts", "blog_tags", "blog_categories", "members"] :
      strcontains(google_bigquery_table.cleaned["blog_posts"].view[0].query, "`test-project.content_pipeline_test_staging.${t}`")
    ])
    error_message = "The blog_posts view must read the staging blog_posts, blog_tags, blog_categories and members tables."
  }
}

run "cleaned_content" {
  command = plan

  assert {
    condition     = google_bigquery_table.content.dataset_id == "content_pipeline_test_cleaned"
    error_message = "The content view must be in the cleaned dataset."
  }

  # The content view reads the cleaned views, not staging.
  assert {
    condition = alltrue([
      for v in ["articles", "blog_posts"] :
      strcontains(google_bigquery_table.content.view[0].query, "`test-project.content_pipeline_test_cleaned.${v}`")
    ]) && !strcontains(google_bigquery_table.content.view[0].query, "content_pipeline_test_staging")
    error_message = "The content view must read the cleaned articles and blog_posts views, not staging."
  }
}

run "analysis_content_per_month" {
  command = plan

  assert {
    condition     = google_bigquery_table.analysis["content_per_month"].dataset_id == "content_pipeline_test_analysis"
    error_message = "The content_per_month view must be in the analysis dataset."
  }

  assert {
    condition     = strcontains(google_bigquery_table.analysis["content_per_month"].view[0].query, "`test-project.content_pipeline_test_cleaned.content`")
    error_message = "The content_per_month view must read the cleaned content view."
  }
}

run "analysis_tag_frequency" {
  command = plan

  assert {
    condition     = google_bigquery_table.analysis["tag_frequency"].dataset_id == "content_pipeline_test_analysis"
    error_message = "The tag_frequency view must be in the analysis dataset."
  }

  assert {
    condition     = strcontains(google_bigquery_table.analysis["tag_frequency"].view[0].query, "`test-project.content_pipeline_test_cleaned.content`")
    error_message = "The tag_frequency view must read the cleaned content view."
  }
}

run "analysis_top_posts_per_category" {
  command = plan

  assert {
    condition     = google_bigquery_table.analysis["top_posts_per_category"].dataset_id == "content_pipeline_test_analysis"
    error_message = "The top_posts_per_category view must be in the analysis dataset."
  }

  assert {
    condition     = strcontains(google_bigquery_table.analysis["top_posts_per_category"].view[0].query, "`test-project.content_pipeline_test_cleaned.blog_posts`")
    error_message = "The top_posts_per_category view must read the cleaned blog_posts view."
  }
}

run "analysis_article_text_stats" {
  command = plan

  assert {
    condition     = google_bigquery_table.analysis["article_text_stats"].dataset_id == "content_pipeline_test_analysis"
    error_message = "The article_text_stats view must be in the analysis dataset."
  }

  assert {
    condition     = strcontains(google_bigquery_table.analysis["article_text_stats"].view[0].query, "`test-project.content_pipeline_test_cleaned.articles`")
    error_message = "The article_text_stats view must read the cleaned articles view."
  }
}

run "analysis_engagement_by_category" {
  command = plan

  assert {
    condition     = google_bigquery_table.analysis["engagement_by_category"].dataset_id == "content_pipeline_test_analysis"
    error_message = "The engagement_by_category view must be in the analysis dataset."
  }

  assert {
    condition     = strcontains(google_bigquery_table.analysis["engagement_by_category"].view[0].query, "`test-project.content_pipeline_test_cleaned.blog_posts`")
    error_message = "The engagement_by_category view must read the cleaned blog_posts view."
  }
}

run "analysis_blog_post_view_velocity" {
  command = plan

  assert {
    condition     = google_bigquery_table.analysis["blog_post_view_velocity"].dataset_id == "content_pipeline_test_analysis"
    error_message = "The blog_post_view_velocity view must be in the analysis dataset."
  }

  assert {
    condition     = strcontains(google_bigquery_table.analysis["blog_post_view_velocity"].view[0].query, "`test-project.content_pipeline_test_cleaned.blog_posts`")
    error_message = "The blog_post_view_velocity view must read the cleaned blog_posts view."
  }
}
