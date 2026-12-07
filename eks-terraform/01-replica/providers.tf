############################################################
# providers.tf
# The provider is the plugin that talks to the AWS API.
# default_tags = automatically stamped on EVERY taggable resource
# this provider creates. This replaces the 5x "!If tagN" blocks
# you had to copy/paste on every resource in the CFT.
############################################################
provider "aws" {
  region = var.region

  default_tags {
    tags = local.common_tags
  }
}
