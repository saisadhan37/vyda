variable "region" {
  type        = string
  description = "AWS region."
}

variable "assume_role_arn" {
  type        = string
  default     = null
  description = "Optional role to assume in the client account."
}

variable "customer_name" {
  type        = string
  description = "Customer name (max 10 chars)."

  validation {
    condition     = length(var.customer_name) > 0 && length(var.customer_name) <= 10
    error_message = "customer_name must be 1-10 characters."
  }
}

variable "environment" {
  type        = string
  description = "Environment (dev, stg, prod)."

  validation {
    condition     = contains(["dev", "stg", "uat", "prod"], var.environment)
    error_message = "environment must be dev, stg, uat or prod."
  }
}

variable "cluster_name" {
  type        = string
  description = "Short cluster name. Final name = <customer>-<env>-<cluster_name>-eks."
}

variable "cluster_version" {
  type        = string
  description = "EKS version, e.g. 1.35. Always set explicitly per environment."

  validation {
    condition     = can(regex("^1\\.[0-9]{2}$", var.cluster_version))
    error_message = "cluster_version must look like 1.35."
  }
}

variable "upgrade_policy" {
  type        = string
  default     = "STANDARD"
  description = "STANDARD or EXTENDED support."

  validation {
    condition     = contains(["STANDARD", "EXTENDED"], var.upgrade_policy)
    error_message = "upgrade_policy must be STANDARD or EXTENDED."
  }
}

# ---------- Network ----------
variable "vpc_id" {
  type        = string
  description = "VPC ID."
}

variable "private_subnet_ids" {
  type        = list(string)
  description = "Private subnets in 3 AZs (minimum 2)."

  validation {
    condition     = length(var.private_subnet_ids) >= 2
    error_message = "Need subnets in at least 2 AZs."
  }
}

# ---------- API endpoint ----------
variable "endpoint_private_access" {
  type        = bool
  default     = true
  description = "Private API endpoint (in-VPC access)."
}

variable "endpoint_public_access" {
  type        = bool
  default     = false
  description = "Public API endpoint. Off by default in production."
}

variable "public_access_cidrs" {
  type        = list(string)
  default     = []
  description = "Allowed CIDRs for the public endpoint. 0.0.0.0/0 is rejected."
}

variable "api_private_access_cidrs" {
  type        = list(string)
  default     = []
  description = "CIDRs (VPN, CI runners, bastion subnets) allowed to reach the private API on 443."
}

# ---------- Access ----------
variable "admin_role_arns" {
  type        = list(string)
  description = "IAM role ARNs that get cluster-admin via EKS access entries. Include your CI/Terraform role if it will use the kubernetes/helm providers. For SSO roles use the ARN WITHOUT the aws-reserved/sso.amazonaws.com/<region>/ path."

  validation {
    condition     = length(var.admin_role_arns) > 0
    error_message = "Provide at least one admin role, otherwise nobody can access the cluster (creator bootstrap admin is disabled)."
  }
}

# ---------- Logging / encryption ----------
variable "log_retention_days" {
  type        = number
  default     = 90
  description = "CloudWatch retention for control plane logs (must be a CloudWatch-supported value, e.g. 30, 90, 365)."
}

variable "kms_deletion_window_days" {
  type        = number
  default     = 30
  description = "Waiting period before the secrets KMS key is deleted."
}

# ---------- Compute ----------
variable "node_groups" {
  description = "Map of managed node groups. Key = node group name."
  type = map(object({
    instance_types = optional(list(string), ["m5.large"])
    capacity_type  = optional(string, "ON_DEMAND") # or SPOT
    ami_type       = optional(string, "AL2023_x86_64_STANDARD")
    min_size       = optional(number, 2)
    desired_size   = optional(number, 2)
    max_size       = optional(number, 6)
    volume_size    = optional(number, 50)
    labels         = optional(map(string), {})
    taints = optional(list(object({
      key    = string
      value  = optional(string)
      effect = string # NO_SCHEDULE | NO_EXECUTE | PREFER_NO_SCHEDULE
    })), [])
  }))
  default = { general = {} }

  validation {
    condition = alltrue([
      for g in values(var.node_groups) :
      g.min_size <= g.desired_size && g.desired_size <= g.max_size
    ])
    error_message = "Every node group must satisfy min_size <= desired_size <= max_size."
  }
}

# ---------- Addons ----------
variable "addon_versions" {
  type        = map(string)
  default     = {}
  description = "Optional pinned addon versions, e.g. { coredns = \"v1.x.y-eksbuild.n\" }. Unset = the EKS default for this cluster version. Pin explicitly in prod tfvars."
}

variable "extra_tags" {
  type        = map(string)
  default     = {}
  description = "Additional tags."
}
