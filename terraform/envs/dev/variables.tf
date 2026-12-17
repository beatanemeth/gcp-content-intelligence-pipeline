variable "alert_email" {
  type        = string
  description = "The email address that receives the function's error alerts; set it in terraform.tfvars."
  sensitive   = true
}

variable "project_id" {
  type        = string
  description = "The ID of the GCP project that Part A provides; set it in terraform.tfvars."
}

variable "region" {
  type        = string
  description = "The GCP region of every regional resource."
  default     = "europe-west1"
}
