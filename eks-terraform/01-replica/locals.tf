############################################################
# locals.tf  --  CFN equivalent: Mappings + Conditions + !Sub helpers
# "locals" = named expressions you can reuse. They are computed,
# never provided by the user.
############################################################
locals {
  # CFN: !Sub '${CustomerName}-${Environment}-${ClusterName}-eks'
  cluster_full_name = "${var.customer_name}-${var.environment}-${var.cluster_name}-eks"

  # Tags applied everywhere (via provider default_tags).
  # merge(): later maps win, so the mandatory tags can't be overridden by extra_tags.
  common_tags = merge(
    var.extra_tags,
    {
      "Customer Name" = var.customer_name
      "Environment"   = var.environment
    }
  )

  # CFN: Mappings -> EKSAddOnVersions (copied verbatim from your CFT; versions 1.32-1.36 only,
  # because those are the only ones the template allowed).
  # Verify with: aws eks describe-addon-versions --kubernetes-version 1.36 --addon-name coredns
  # Keys are the real EKS addon names so we can for_each over this map in addons.tf.
  addon_versions = {
    "1.32" = {
      "coredns"    = "v1.11.4-eksbuild.2"
      "kube-proxy" = "v1.32.0-eksbuild.2"
      "vpc-cni"    = "v1.19.2-eksbuild.1"
    }
    "1.33" = {
      "coredns"    = "v1.12.4-eksbuild.18"
      "kube-proxy" = "v1.33.10-eksbuild.13"
      "vpc-cni"    = "v1.20.3-eksbuild.1"
    }
    "1.34" = {
      "coredns"    = "v1.13.2-eksbuild.11"
      "kube-proxy" = "v1.34.6-eksbuild.13"
      "vpc-cni"    = "v1.20.3-eksbuild.1"
    }
    "1.35" = {
      "coredns"    = "v1.14.3-eksbuild.3"
      "kube-proxy" = "v1.35.3-eksbuild.13"
      "vpc-cni"    = "v1.20.3-eksbuild.1"
    }
    "1.36" = {
      "coredns"    = "v1.14.3-eksbuild.3"
      "kube-proxy" = "v1.36.0-eksbuild.9"
      "vpc-cni"    = "v1.20.3-eksbuild.1"
    }
  }
}
