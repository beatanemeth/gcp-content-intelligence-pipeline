# Bucket names are global across GCP: the suffix keeps the name free for this project.
resource "random_id" "bucket_suffix" {
  byte_length = 4
}

# The landing zone: raw/ keeps every upload, processed/ the NDJSON of each upload.
resource "google_storage_bucket" "data" {
  name     = "${local.name_prefix}-data-${random_id.bucket_suffix.hex}"
  project  = var.project_id
  location = var.region

  # Part B is destroyed after each deployment, the uploads included.
  force_destroy = true

  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"

  # Old uploads are rarely read: a colder class costs less to store.
  lifecycle_rule {
    action {
      type          = "SetStorageClass"
      storage_class = "NEARLINE"
    }

    condition {
      age                   = 30
      matches_storage_class = ["STANDARD"]
    }
  }

  # Soft delete keeps deleted objects, and bills them, for 7 days by default.
  soft_delete_policy {
    retention_duration_seconds = 0
  }
}

# The function's zipped code, in its own bucket: IAM is granted per bucket,
# so the runtime can write data but never code.
resource "google_storage_bucket" "source" {
  name     = "${local.name_prefix}-source-${random_id.bucket_suffix.hex}"
  project  = var.project_id
  location = var.region

  force_destroy = true

  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"

  soft_delete_policy {
    retention_duration_seconds = 0
  }
}
