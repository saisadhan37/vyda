provider "aws" {
  region = var.region

  # Multi-client pattern: run from a central account and assume a role into the client account.
  dynamic "assume_role" {
    for_each = var.assume_role_arn == null ? [] : [var.assume_role_arn]
    content {
      role_arn = assume_role.value
    }
  }

  default_tags {
    tags = local.tags
  }
}
