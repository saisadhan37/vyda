############################################################
# Remote state. NEVER keep production state on a laptop.
# Backend blocks cannot use variables, so values live in a
# separate file:  terraform init -backend-config=backend.hcl
# One state file per customer/env/stack keeps the blast radius small.
############################################################
terraform {
  backend "s3" {}
}
