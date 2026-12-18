variable "alert_email" {
  type        = string
  description = "The email address that receives the function's error alerts; set it in terraform.tfvars."
  sensitive   = true
}

variable "article_author" {
  type        = string
  description = "The author's name, the same for every article; set it in terraform.tfvars."
}

variable "article_base_url" {
  type        = string
  description = "The site's address, such as https://example.com; set it in terraform.tfvars."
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
