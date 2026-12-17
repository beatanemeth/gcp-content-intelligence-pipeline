output "data_bucket_name" {
  description = "The name of the data bucket, with its random suffix; the upload script writes to it."
  value       = google_storage_bucket.data.name
}
