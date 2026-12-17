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
