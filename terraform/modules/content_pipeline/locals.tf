locals {
  # Every cloud name starts with this prefix, such as content-pipeline-dev-runtime.
  name_prefix = "content-pipeline-${var.environment}"
}
