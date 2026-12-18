# Terraform prints only the environment's outputs, so the module's output is repeated here.
output "data_bucket_name" {
  description = "The name of the data bucket, with its random suffix; the upload script writes to it."
  value       = module.content_pipeline.data_bucket_name
}
