provider "google" {
  project = var.project_id
  region  = var.region
}

module "content_pipeline" {
  source = "../../modules/content_pipeline"

  alert_email      = var.alert_email
  article_author   = var.article_author
  article_base_url = var.article_base_url
  environment      = "dev"
  project_id       = var.project_id
  region           = var.region
}
