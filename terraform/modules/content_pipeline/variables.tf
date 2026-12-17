variable "alert_email" {
  type        = string
  description = "The email address that receives the function's error alerts."
  sensitive   = true
}

variable "environment" {
  type        = string
  description = "The environment, used in the cloud names, such as dev, test or prod."

  # A service account ID has at most 30 characters: content-pipeline-<env>-runtime.
  validation {
    condition     = can(regex("^[a-z0-9]{1,5}$", var.environment))
    error_message = "The environment must be 1 to 5 lowercase letters or digits, such as dev or prod."
  }
}

variable "project_id" {
  type        = string
  description = "The ID of the GCP project that Part A provides."
}

variable "region" {
  type        = string
  description = "The GCP region of every regional resource."
}
