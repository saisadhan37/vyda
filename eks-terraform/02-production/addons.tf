############################################################
# Addons, in the order they actually need to exist:
#   1) vpc-cni, kube-proxy        -> BEFORE nodes (nodes can't become Ready without them)
#   2) node groups
#   3) coredns, pod-identity-agent -> AFTER nodes (they run pods)
#   4) aws-ebs-csi-driver          -> after the agent + its IAM association
#
# addon_version = null means "EKS default for this Kubernetes version".
# In prod, pin versions via var.addon_versions so upgrades are deliberate.
############################################################
resource "aws_eks_addon" "before_compute" {
  for_each = toset(["vpc-cni", "kube-proxy"])

  cluster_name                = aws_eks_cluster.this.name
  addon_name                  = each.key
  addon_version               = lookup(var.addon_versions, each.key, null)
  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "PRESERVE" # don't clobber settings we or the team changed on purpose
}

resource "aws_eks_addon" "after_compute" {
  for_each = toset(["coredns", "eks-pod-identity-agent"])

  cluster_name                = aws_eks_cluster.this.name
  addon_name                  = each.key
  addon_version               = lookup(var.addon_versions, each.key, null)
  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "PRESERVE"

  depends_on = [aws_eks_node_group.this]
}

resource "aws_eks_pod_identity_association" "ebs_csi" {
  cluster_name    = aws_eks_cluster.this.name
  namespace       = "kube-system"
  service_account = "ebs-csi-controller-sa"
  role_arn        = aws_iam_role.ebs_csi.arn
}

resource "aws_eks_addon" "ebs_csi" {
  cluster_name                = aws_eks_cluster.this.name
  addon_name                  = "aws-ebs-csi-driver"
  addon_version               = lookup(var.addon_versions, "aws-ebs-csi-driver", null)
  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "PRESERVE"

  depends_on = [
    aws_eks_addon.after_compute,
    aws_eks_pod_identity_association.ebs_csi,
  ]
}
