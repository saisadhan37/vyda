############################################################
# Control plane
############################################################

# Create the log group ourselves so we control retention.
# If EKS creates it, retention is "never expire" (cost + compliance problem).
resource "aws_cloudwatch_log_group" "cluster" {
  name              = "/aws/eks/${local.name}/cluster"
  retention_in_days = var.log_retention_days
}

resource "aws_eks_cluster" "this" {
  name     = local.name
  role_arn = aws_iam_role.cluster.arn
  version  = var.cluster_version

  # We install vpc-cni / kube-proxy / coredns ourselves as MANAGED addons (addons.tf),
  # so EKS must not auto-install the self-managed ones. Changing this later = cluster replacement.
  bootstrap_self_managed_addons = false

  upgrade_policy {
    support_type = var.upgrade_policy
  }

  # API mode = access entries only (no aws-auth ConfigMap). Auditable and Terraform-managed.
  # Creator bootstrap admin is OFF: access is granted explicitly in access.tf.
  access_config {
    authentication_mode                         = "API"
    bootstrap_cluster_creator_admin_permissions = false
  }

  encryption_config {
    resources = ["secrets"]
    provider {
      key_arn = aws_kms_key.secrets.arn
    }
  }

  enabled_cluster_log_types = ["api", "audit", "authenticator", "controllerManager", "scheduler"]

  vpc_config {
    subnet_ids              = var.private_subnet_ids
    security_group_ids      = [aws_security_group.api_access.id]
    endpoint_private_access = var.endpoint_private_access
    endpoint_public_access  = var.endpoint_public_access
    public_access_cidrs     = var.endpoint_public_access ? var.public_access_cidrs : null
  }

  depends_on = [
    aws_iam_role_policy_attachment.cluster,
    aws_iam_role_policy.cluster_kms,
    aws_cloudwatch_log_group.cluster,
  ]

  lifecycle {
    precondition {
      condition     = var.endpoint_public_access || var.endpoint_private_access
      error_message = "At least one of public/private endpoint access must be enabled."
    }
    precondition {
      condition = (
        !var.endpoint_public_access ||
        (length(var.public_access_cidrs) > 0 && !contains(var.public_access_cidrs, "0.0.0.0/0"))
      )
      error_message = "When the public endpoint is enabled, public_access_cidrs must be set and must not contain 0.0.0.0/0."
    }
  }
}
