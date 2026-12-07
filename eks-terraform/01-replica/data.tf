############################################################
# data.tf  --  CFN equivalent: pseudo parameters (AWS::Partition) + lookups
# "data" blocks READ existing things; they never create anything.
############################################################

# CFN: ${AWS::Partition}
data "aws_partition" "current" {}

# Look up the VPC so we get its CIDR automatically.
# This removes the VPCCIDR parameter (one less thing to get wrong).
data "aws_vpc" "selected" {
  id = var.vpc_id
}
