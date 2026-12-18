# Shared by every test file. The provider checks the member format before any
# call, so a random mock value fails every grant.
mock_resource "google_service_account" {
  defaults = {
    member = "serviceAccount:mock@test-project.iam.gserviceaccount.com"
  }
}
