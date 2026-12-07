############################################################
# Managed node groups (for_each = add a group by adding a map entry)
############################################################
resource "aws_launch_template" "node" {
  for_each = var.node_groups

  name_prefix            = "${local.name}-${each.key}-"
  update_default_version = true

  # NOTE: no instance_type and no SGs here.
  #  - instance types live on the node group (needed for multi-type / Spot).
  #  - no SG => EKS attaches the managed cluster security group.

  block_device_mappings {
    device_name = "/dev/xvda"
    ebs {
      volume_size           = each.value.volume_size
      volume_type           = "gp3"
      encrypted             = "true"
      delete_on_termination = "true"
    }
  }

  # IMDSv2 required + hop limit 1: pods cannot steal the node role credentials.
  # Pods get AWS access via Pod Identity / IRSA instead.
  # (Tools that need the VPC ID, e.g. AWS Load Balancer Controller, must be given it explicitly.)
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  tag_specifications {
    resource_type = "instance"
    tags          = merge(local.tags, { Name = "${local.name}-${each.key}" })
  }

  tag_specifications {
    resource_type = "volume"
    tags          = local.tags
  }
}

resource "aws_eks_node_group" "this" {
  for_each = var.node_groups

  cluster_name    = aws_eks_cluster.this.name
  node_group_name = each.key
  node_role_arn   = aws_iam_role.node.arn
  subnet_ids      = var.private_subnet_ids

  ami_type       = each.value.ami_type
  capacity_type  = each.value.capacity_type
  instance_types = each.value.instance_types
  labels         = each.value.labels

  scaling_config {
    min_size     = each.value.min_size
    desired_size = each.value.desired_size
    max_size     = each.value.max_size
  }

  # Rolling node upgrades: at most a third of the group unavailable at once.
  update_config {
    max_unavailable_percentage = 33
  }

  dynamic "taint" {
    for_each = each.value.taints
    content {
      key    = taint.value.key
      value  = taint.value.value
      effect = taint.value.effect
    }
  }

  launch_template {
    id      = aws_launch_template.node[each.key].id
    version = aws_launch_template.node[each.key].latest_version
  }

  # Nodes need vpc-cni + kube-proxy to become Ready, so those addons come first.
  depends_on = [
    aws_iam_role_policy_attachment.node,
    aws_eks_addon.before_compute,
  ]

  lifecycle {
    # Cluster Autoscaler / Karpenter / HPA change desired_size at runtime.
    # Without this, every `terraform apply` would reset it.
    ignore_changes = [scaling_config[0].desired_size]
  }
}
