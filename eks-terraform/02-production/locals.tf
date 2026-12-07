locals {
  name = "${var.customer_name}-${var.environment}-${var.cluster_name}-eks"

  tags = merge(var.extra_tags, {
    "Customer Name" = var.customer_name
    "Environment"   = var.environment
    "ManagedBy"     = "terraform"
  })

  node_policies = [
    "AmazonEKSWorkerNodePolicy",
    "AmazonEKS_CNI_Policy",
    "AmazonEC2ContainerRegistryReadOnly",
    "AmazonSSMManagedInstanceCore",
  ]
}

data "aws_partition" "current" {}
