############################################################
# variables.tf  --  CFN equivalent: Parameters
# CFN AllowedValues / MinLength / ConstraintDescription  ==>  validation {}
############################################################
variable "region" {
  type        = string
  description = "AWS region to deploy into (CFN got this implicitly from the stack's region)."
}

# ---------- Environment details ----------
variable "environment" {
  type        = string
  default     = "dev"
  description = "Environment name (dev, stg, prod ...)."

  validation {
    condition     = length(var.environment) >= 3 && length(var.environment) <= 6
    error_message = "environment must be 3-6 characters (same as MinLength/MaxLength in the CFT)."
  }
}

variable "customer_name" {
  type        = string
  description = "Customer name, used in resource names and tags."

  validation {
    condition     = length(var.customer_name) > 0 && length(var.customer_name) <= 10
    error_message = "customer_name must be 1-10 characters."
  }
}

# ---------- Cluster details ----------
variable "cluster_name" {
  type        = string
  description = "Short cluster name. Final name = <customer>-<env>-<cluster_name>-eks."
}

variable "cluster_version" {
  type        = string
  default     = "1.36"
  description = "EKS Kubernetes version."

  validation {
    condition     = contains(["1.32", "1.33", "1.34", "1.35", "1.36"], var.cluster_version)
    error_message = "Must be one of 1.32 - 1.36 (the versions that have addon mappings in locals.tf)."
  }
}

variable "upgrade_policy" {
  type        = string
  default     = "STANDARD"
  description = "EKS support policy: STANDARD or EXTENDED (extended = paid extra support window)."

  validation {
    condition     = contains(["STANDARD", "EXTENDED"], var.upgrade_policy)
    error_message = "upgrade_policy must be STANDARD or EXTENDED."
  }
}

variable "require_cluster_creator_admin_permissions" {
  type        = bool
  default     = true
  description = "Give the IAM principal that creates the cluster admin access (bootstrap_cluster_creator_admin_permissions)."
}

variable "node_instance_type" {
  type        = string
  default     = "t3.small"
  description = "EC2 instance type for the nodes."

  # The CFT had a ~50 line AllowedValues list. A regex check is far easier to maintain.
  validation {
    condition     = can(regex("^[a-z0-9]+\\.[a-z0-9]+$", var.node_instance_type))
    error_message = "node_instance_type must look like m5.large."
  }
}

variable "node_volume_size" {
  type        = number
  default     = 20
  description = "Root EBS volume size (GiB) for each node."
}

variable "ami_type" {
  type        = string
  default     = "AL2023_x86_64_STANDARD"
  description = "EKS optimized AMI type for the node group."

  validation {
    condition = contains([
      "AL2_x86_64", "AL2_x86_64_GPU", "AL2_ARM_64", "CUSTOM",
      "BOTTLEROCKET_ARM_64", "BOTTLEROCKET_x86_64",
      "BOTTLEROCKET_ARM_64_NVIDIA", "BOTTLEROCKET_x86_64_NVIDIA",
      "WINDOWS_CORE_2019_x86_64", "WINDOWS_FULL_2019_x86_64",
      "WINDOWS_CORE_2022_x86_64", "WINDOWS_FULL_2022_x86_64",
      "AL2023_x86_64_STANDARD", "AL2023_ARM_64_STANDARD",
    ], var.ami_type)
    error_message = "Unsupported ami_type."
  }
}

variable "node_group_min_size" {
  type        = number
  default     = 1
  description = "Minimum nodes."
}

variable "node_group_desired_size" {
  type        = number
  default     = 2
  description = "Desired nodes."
}

variable "node_group_max_size" {
  type        = number
  default     = 7
  description = "Maximum nodes."

  # Cross-variable validation (Terraform >= 1.9). CFN could not do this at all.
  validation {
    condition = (
      var.node_group_min_size <= var.node_group_desired_size &&
      var.node_group_desired_size <= var.node_group_max_size
    )
    error_message = "Must satisfy min <= desired <= max."
  }
}

variable "enable_cluster_logging" {
  type        = bool
  default     = false
  description = "Enable api, audit, authenticator, controllerManager, scheduler logs."
}

variable "endpoint_public_access" {
  type        = bool
  default     = true
  description = "Enable the public API endpoint."
}

variable "endpoint_private_access" {
  type        = bool
  default     = true
  description = "Enable the private API endpoint."
}

variable "public_access_cidrs" {
  type        = list(string)
  default     = ["0.0.0.0/0"]
  description = "CIDRs allowed to reach the public endpoint (only used if public access is on)."
}

# ---------- Network ----------
variable "vpc_id" {
  type        = string
  description = "VPC to deploy into. (CFN used the AWS::EC2::VPC::Id parameter type for the picker.)"
}

variable "private_subnet_ids" {
  type        = list(string)
  description = "Private subnet IDs (2+ AZs; 3 recommended). Replaces PrivateSubnet1/2/3."

  validation {
    condition     = length(var.private_subnet_ids) >= 2
    error_message = "EKS needs subnets in at least 2 AZs."
  }
}

# ---------- Tags ----------
variable "extra_tags" {
  type        = map(string)
  default     = {}
  description = "Any additional tags. Replaces Key1..Key5 / Value1..Value5 (and all the !If conditions)."
}
