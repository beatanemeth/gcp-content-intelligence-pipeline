# A minimum only: the environment pins the range and the lock file the exact version.
terraform {
  required_version = ">= 1.16"

  required_providers {
    archive = {
      source  = "hashicorp/archive"
      version = ">= 2.4"
    }
    google = {
      source  = "hashicorp/google"
      version = ">= 8.12"
    }
    random = {
      source  = "hashicorp/random"
      version = ">= 3.9"
    }
    time = {
      source  = "hashicorp/time"
      version = ">= 0.13"
    }
  }
}
