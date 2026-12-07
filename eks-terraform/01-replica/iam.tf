############################################################
# iam.tf  --  CFN: ClusterRole, NodeInstanceRole
############################################################

# ---------- Cluster role ----------
# The trust policy is built with a data source (typed, validated HCL)
# instead of hand-written JSON.
data "aws_iam_policy_document" "cluster_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["eks.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "cluster" {
  name               = "${local.cluster_full_name}-cluster-role" # IAM role names max 64 chars
  assume_role_policy = data.aws_iam_policy_document.cluster_assume.json
  path               = "/"
}

# CFN's ManagedPolicyArns was a property of the role. In Terraform each attachment
# is its OWN resource -> we must tell the cluster to wait for it (see depends_on in eks.tf).
resource "aws_iam_role_policy_attachment" "cluster" {
  role       = aws_iam_role.cluster.name
  policy_arn = "arn:${data.aws_partition.current.partition}:iam::aws:policy/AmazonEKSClusterPolicy"
}

# ---------- Node role ----------
data "aws_iam_policy_document" "node_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "node" {
  name               = "${local.cluster_full_name}-node-role"
  assume_role_policy = data.aws_iam_policy_document.node_assume.json
  path               = "/"
}

# for_each over a set -> one attachment resource per policy, no copy/paste.
resource "aws_iam_role_policy_attachment" "node" {
  for_each = toset([
    "AmazonEKSWorkerNodePolicy",
    "AmazonEKS_CNI_Policy",
    "AmazonEC2ContainerRegistryReadOnly",
    "AmazonSSMManagedInstanceCore",
  ])

  role       = aws_iam_role.node.name
  policy_arn = "arn:${data.aws_partition.current.partition}:iam::aws:policy/${each.value}"
}
