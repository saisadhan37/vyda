############################################################
# Security groups: far smaller than the CFT.
#
# EKS creates a "cluster security group" automatically that already allows
# node <-> control plane traffic. Nodes without a custom SG in the launch
# template get it attached. So the ~10 hand-written rules in the CFT
# (including "allow ALL protocols from the whole VPC CIDR") are not needed.
#
# The only extra SG: lets approved CIDRs (VPN / CI runners) reach the
# PRIVATE API endpoint on 443.
############################################################
resource "aws_security_group" "api_access" {
  name        = "${local.name}-api-access"
  description = "HTTPS access to the EKS private API endpoint"
  vpc_id      = var.vpc_id

  tags = {
    Name = "${local.name}-api-access"
  }
}

resource "aws_vpc_security_group_ingress_rule" "api_https" {
  for_each = toset(var.api_private_access_cidrs)

  security_group_id = aws_security_group.api_access.id
  description       = "HTTPS to EKS API"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = each.value
}
