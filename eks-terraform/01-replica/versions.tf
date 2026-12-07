############################################################
# versions.tf  --  CFN equivalent: AWSTemplateFormatVersion
# Pins the Terraform CLI + provider versions so every engineer
# (and CI) gets identical behaviour. Commit .terraform.lock.hcl too.
############################################################
terraform {
  required_version = ">= 1.9"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.81, < 7.0"
    }
  }
}
