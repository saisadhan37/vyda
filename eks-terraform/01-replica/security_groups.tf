############################################################
# security_groups.tf  --  CFN: the two SGs + all Ingress/Egress resources
#
# IMPORTANT DIFFERENCE vs CloudFormation:
#   Terraform REMOVES the default "allow all outbound" rule from a new SG.
#   CFN kept it. So the node SG needs an explicit egress rule below,
#   otherwise nodes cannot pull images / reach the EKS API / SSM.
#
# We use the newer aws_vpc_security_group_{ingress,egress}_rule resources
# (one rule = one resource). Never mix these with inline ingress{}/egress{} blocks.
############################################################

resource "aws_security_group" "cluster" {
  name        = "${local.cluster_full_name}-cp-sg"
  description = "Security group for the cluster"
  vpc_id      = var.vpc_id

  tags = {
    Name = "${local.cluster_full_name}-cp-sg"
    # NOTE: the CFT tagged with ${CustomerName}-${Environment}, which did not match the real
    # cluster name. Fixed here to use the actual cluster name.
    "kubernetes.io/cluster/${local.cluster_full_name}" = "owned"
  }
}

resource "aws_security_group" "node" {
  name        = "${local.cluster_full_name}-node-sg"
  description = "Security group for all nodes in the cluster"
  vpc_id      = var.vpc_id

  tags = {
    Name                                               = "${local.cluster_full_name}-node-sg"
    "kubernetes.io/cluster/${local.cluster_full_name}" = "owned"
  }
}

# ---------------- Node SG rules ----------------
resource "aws_vpc_security_group_ingress_rule" "node_from_cluster_all" {
  security_group_id            = aws_security_group.node.id
  description                  = "Allow all traffic from the control plane SG"
  ip_protocol                  = "-1" # -1 = all protocols (ports not set)
  referenced_security_group_id = aws_security_group.cluster.id
}

resource "aws_vpc_security_group_ingress_rule" "node_from_vpc_all" {
  security_group_id = aws_security_group.node.id
  description       = "Allow all traffic from inside the VPC"
  ip_protocol       = "-1"
  cidr_ipv4         = data.aws_vpc.selected.cidr_block
}

resource "aws_vpc_security_group_ingress_rule" "node_from_cluster_kubelet" {
  security_group_id            = aws_security_group.node.id
  description                  = "Worker kubelets and pods receive traffic from the control plane"
  ip_protocol                  = "tcp"
  from_port                    = 1025
  to_port                      = 65535
  referenced_security_group_id = aws_security_group.cluster.id
}

resource "aws_vpc_security_group_ingress_rule" "node_from_cluster_443" {
  security_group_id            = aws_security_group.node.id
  description                  = "Extension API servers on 443 receive traffic from the control plane"
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
  referenced_security_group_id = aws_security_group.cluster.id
}

# Explicit egress: REQUIRED in Terraform (see header).
resource "aws_vpc_security_group_egress_rule" "node_all_out" {
  security_group_id = aws_security_group.node.id
  description       = "Allow all outbound"
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

# ---------------- Control plane SG rules ----------------
resource "aws_vpc_security_group_ingress_rule" "cluster_from_node_443" {
  security_group_id            = aws_security_group.cluster.id
  description                  = "Pods talk to the cluster API server"
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
  referenced_security_group_id = aws_security_group.node.id
}

resource "aws_vpc_security_group_ingress_rule" "cluster_from_vpc_all" {
  security_group_id = aws_security_group.cluster.id
  description       = "Allow VPC traffic to the cluster API server"
  ip_protocol       = "-1"
  cidr_ipv4         = data.aws_vpc.selected.cidr_block
}

resource "aws_vpc_security_group_egress_rule" "cluster_to_node_kubelet" {
  security_group_id            = aws_security_group.cluster.id
  description                  = "Control plane to worker kubelets and pods"
  ip_protocol                  = "tcp"
  from_port                    = 1025
  to_port                      = 65535
  referenced_security_group_id = aws_security_group.node.id
}

resource "aws_vpc_security_group_egress_rule" "cluster_to_node_443" {
  security_group_id            = aws_security_group.cluster.id
  description                  = "Control plane to extension API servers on 443"
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
  referenced_security_group_id = aws_security_group.node.id
}
