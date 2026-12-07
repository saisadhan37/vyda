############################################################
# eks.tf  --  CFN: Cluster, NodeLaunchTemplate, EKSNodegroup
############################################################

resource "aws_eks_cluster" "this" {
  name     = local.cluster_full_name
  role_arn = aws_iam_role.cluster.arn
  version  = var.cluster_version

  upgrade_policy {
    support_type = var.upgrade_policy
  }

  access_config {
    authentication_mode                         = "API_AND_CONFIG_MAP"
    bootstrap_cluster_creator_admin_permissions = var.require_cluster_creator_admin_permissions
  }

  # CFN: !If [ClusterLoggingEnabled, {...}, !Ref AWS::NoValue]
  # TF:  a ternary that yields an empty list when disabled.
  enabled_cluster_log_types = var.enable_cluster_logging ? [
    "api", "audit", "authenticator", "controllerManager", "scheduler"
  ] : []

  vpc_config {
    subnet_ids              = var.private_subnet_ids
    security_group_ids      = [aws_security_group.cluster.id]
    endpoint_public_access  = var.endpoint_public_access
    endpoint_private_access = var.endpoint_private_access
    public_access_cidrs     = var.public_access_cidrs
  }

  # CFN resolved role + policies atomically. Here the policy attachment is a separate
  # resource, so we must wait for it explicitly or cluster creation can race and fail.
  depends_on = [aws_iam_role_policy_attachment.cluster]

  lifecycle {
    precondition {
      condition     = var.endpoint_public_access || var.endpoint_private_access
      error_message = "Public and private endpoint access cannot both be false."
    }
  }
}

# ---------------- Launch template ----------------
resource "aws_launch_template" "node" {
  name_prefix            = "${local.cluster_full_name}-node-"
  instance_type          = var.node_instance_type
  vpc_security_group_ids = [aws_security_group.node.id]

  block_device_mappings {
    device_name = "/dev/xvda" # root device on AL2/AL2023 (Bottlerocket differs)
    ebs {
      volume_size           = var.node_volume_size
      volume_type           = "gp3"
      delete_on_termination = "true" # this argument is a *string* in the aws provider
    }
  }

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "optional" # same as CFT (IMDSv1 still allowed) - see production folder
    http_put_response_hop_limit = 2
  }

  # default_tags do NOT reach instances launched by the ASG, so tag them here.
  tag_specifications {
    resource_type = "instance"
    tags = merge(local.common_tags, {
      Name = "${var.customer_name}-${var.environment}-NodeInstance"
    })
  }
}

# ---------------- Managed node group ----------------
resource "aws_eks_node_group" "this" {
  cluster_name    = aws_eks_cluster.this.name
  node_group_name = "${var.customer_name}-${var.environment}-NodeGroup"
  node_role_arn   = aws_iam_role.node.arn
  subnet_ids      = var.private_subnet_ids
  ami_type        = var.ami_type

  scaling_config {
    min_size     = var.node_group_min_size
    desired_size = var.node_group_desired_size
    max_size     = var.node_group_max_size
  }

  # NOTE: no instance_types here - the launch template already sets the instance type.
  launch_template {
    id      = aws_launch_template.node.id
    version = aws_launch_template.node.latest_version
  }

  depends_on = [aws_iam_role_policy_attachment.node]
}
