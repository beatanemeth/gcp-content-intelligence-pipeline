variable "alert_email" {
  type        = string
  description = "The email address that receives the function's error alerts."
  sensitive   = true
}

variable "article_author" {
  type        = string
  description = "The author's name, the same for every article; the export has no author field."
}

variable "article_base_url" {
  type        = string
  description = "The site's address, such as https://example.com; each article's url is this plus its articleLink."

  # articleLink starts with a slash, so a trailing slash would double it.
  validation {
    condition     = can(regex("^https://[^/]+$", var.article_base_url))
    error_message = "The article base URL must start with https:// and have no path or trailing slash, such as https://example.com."
  }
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
