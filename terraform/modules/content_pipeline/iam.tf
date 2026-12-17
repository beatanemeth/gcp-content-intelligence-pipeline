locals {
  # One identity per job, so each gets only the roles its job needs.
  service_accounts = {
    build   = "Content pipeline: function build"
    trigger = "Content pipeline: event trigger"
    runtime = "Content pipeline: function runtime"
  }
}

resource "google_service_account" "pipeline" {
  for_each = local.service_accounts

  account_id   = "${local.name_prefix}-${each.key}"
  display_name = "${each.value} (${var.environment})"
  project      = var.project_id
}
