############################################################
# addons.tf  --  CFN: CoreDNSAddon, KubeProxyAddon, VpcCniAddon
# One for_each over the version map replaces three near-identical resources.
############################################################
resource "aws_eks_addon" "this" {
  for_each = local.addon_versions[var.cluster_version]

  cluster_name  = aws_eks_cluster.this.name
  addon_name    = each.key   # coredns | kube-proxy | vpc-cni
  addon_version = each.value # from the map in locals.tf

  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "OVERWRITE"

  # CoreDNS pods need nodes to schedule on. In CFN the addons had no ordering and
  # CoreDNS could sit "Degraded" until timeout. Waiting for the node group fixes it.
  depends_on = [aws_eks_node_group.this]
}
