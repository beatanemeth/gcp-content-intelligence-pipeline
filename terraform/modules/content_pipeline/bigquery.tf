locals {
  # Dataset IDs allow letters, digits and underscores only, not hyphens.
  dataset_prefix = replace(local.name_prefix, "-", "_")

  datasets = {
    staging  = "The data as delivered: one table per export file, strict schemas."
    cleaned  = "The staging data renamed, typed and joined, as views."
    analysis = "One view per question, on the cleaned views."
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
