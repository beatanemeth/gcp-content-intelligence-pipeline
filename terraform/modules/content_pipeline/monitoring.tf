resource "google_monitoring_notification_channel" "email" {
  display_name = "${local.name_prefix} alert email"
  project      = var.project_id
  type         = "email"

  labels = {
    email_address = var.alert_email
  }
}

# A log-match condition opens an incident on the first matching log entry.
resource "google_monitoring_alert_policy" "function_error" {
  display_name          = "${local.name_prefix} function errors"
  project               = var.project_id
  combiner              = "OR"
  severity              = "ERROR"
  notification_channels = [google_monitoring_notification_channel.email.name]

  # A Cloud Run function runs as a Cloud Run service of the same name. ERROR covers
  # the failed data checks and, in the request log, a failed run (HTTP 500).
  conditions {
    display_name = "An ERROR log from the function"

    condition_matched_log {
      filter = <<-EOT
        resource.type="cloud_run_revision"
        resource.labels.service_name="${google_cloudfunctions2_function.processor.name}"
        severity>=ERROR
      EOT
    }
  }

  # Required for log-match conditions: a retried event logs again, so one email per 5 minutes.
  alert_strategy {
    auto_close = "1800s"

    notification_rate_limit {
      period = "300s"
    }
  }

  documentation {
    content   = "The content pipeline function logged an error. Open Logs Explorer with this policy's filter to see the failed check or load."
    mime_type = "text/markdown"
  }
}
