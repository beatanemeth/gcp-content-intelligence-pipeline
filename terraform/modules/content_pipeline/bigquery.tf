locals {
  # Dataset IDs allow letters, digits and underscores only, not hyphens.
  dataset_prefix = replace(local.name_prefix, "-", "_")

  datasets = {
    staging  = "The data as delivered: one table per export file, strict schemas."
    cleaned  = "The staging data renamed, typed and joined, as views."
    analysis = "One view per question, on the cleaned views."
  }

  # One table per export file, named after it.
  staging_tables = toset([
    "article_categories",
    "articles",
    "blog_categories",
    "blog_posts",
    "blog_tags",
    "members",
  ])

  # The values templatefile() fills into every view's SQL.
  sql_placeholders = {
    article_author   = var.article_author
    article_base_url = var.article_base_url
    cleaned_dataset  = google_bigquery_dataset.layer["cleaned"].dataset_id
    project          = var.project_id
    staging_dataset  = google_bigquery_dataset.layer["staging"].dataset_id
  }
}

resource "google_bigquery_dataset" "layer" {
  for_each = local.datasets

  dataset_id  = "${local.dataset_prefix}_${each.key}"
  project     = var.project_id
  description = each.value
  # Load jobs need the bucket and the dataset in the same location.
  location = var.region

  # Part B is destroyed after each deployment, the tables included.
  delete_contents_on_destroy = true
}

# Strict schemas with the Wix field names: a load with an unknown field fails.
resource "google_bigquery_table" "staging" {
  for_each = local.staging_tables

  dataset_id = google_bigquery_dataset.layer["staging"].dataset_id
  project    = var.project_id
  table_id   = each.key

  schema = file("${path.module}/schemas/${each.key}.json")

  # The default (true) blocks destroy; Part B is destroyed after each deployment.
  deletion_protection = false
}

# A view stores its query, not data: every query reads the current staging tables.
resource "google_bigquery_table" "cleaned" {
  for_each = toset(["articles", "blog_posts"])

  dataset_id = google_bigquery_dataset.layer["cleaned"].dataset_id
  project    = var.project_id
  table_id   = each.key

  view {
    query          = templatefile("${path.module}/templates/cleaned/${each.key}.sql.tftpl", local.sql_placeholders)
    use_legacy_sql = false
  }

  deletion_protection = false

  # BigQuery checks the SQL when it creates the view; Terraform cannot see the
  # table names inside it.
  depends_on = [google_bigquery_table.staging]
}

# Its own block: content reads the other cleaned views, and one for_each instance
# cannot depend on another instance of the same block.
resource "google_bigquery_table" "content" {
  dataset_id = google_bigquery_dataset.layer["cleaned"].dataset_id
  project    = var.project_id
  table_id   = "content"

  view {
    query          = templatefile("${path.module}/templates/cleaned/content.sql.tftpl", local.sql_placeholders)
    use_legacy_sql = false
  }

  deletion_protection = false

  depends_on = [google_bigquery_table.cleaned]
}

# One view per question, on the cleaned views.
resource "google_bigquery_table" "analysis" {
  for_each = toset(["content_per_month", "tag_frequency", "top_posts_per_category", "article_text_stats", "engagement_by_category", "blog_post_view_velocity"])

  dataset_id = google_bigquery_dataset.layer["analysis"].dataset_id
  project    = var.project_id
  table_id   = each.key

  view {
    query          = templatefile("${path.module}/templates/analysis/${each.key}.sql.tftpl", local.sql_placeholders)
    use_legacy_sql = false
  }

  deletion_protection = false

  depends_on = [google_bigquery_table.cleaned, google_bigquery_table.content]
}
