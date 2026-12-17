# No real calls to GCP: the mock provider returns fake values.
mock_provider "google" {
  source = "./tests/mocks"
}

# The real time_sleep would wait 120 seconds in every apply run.
mock_provider "time" {}

variables {
  alert_email      = "alerts@example.com"
  article_author   = "Dr. Lorem Ipsum"
  article_base_url = "https://example.com"
  environment      = "test"
  project_id       = "test-project"
  region           = "europe-west1"
}

# apply, not plan: the channel name exists only after creation.
run "alert" {
  command = apply

  assert {
    condition     = google_monitoring_notification_channel.email.labels["email_address"] == "alerts@example.com"
    error_message = "The channel must send to the alert_email variable."
  }

  assert {
    condition     = tolist(google_monitoring_alert_policy.function_error.notification_channels) == tolist([google_monitoring_notification_channel.email.name])
    error_message = "The policy must notify the email channel."
  }

  assert {
    condition = alltrue([
      for part in [
        "resource.type=\"cloud_run_revision\"",
        "resource.labels.service_name=\"content-pipeline-test-processor\"",
        "severity>=ERROR",
      ] : strcontains(one(one(google_monitoring_alert_policy.function_error.conditions).condition_matched_log).filter, part)
    ])
    error_message = "The filter must match the function's own ERROR logs and nothing else."
  }
}
