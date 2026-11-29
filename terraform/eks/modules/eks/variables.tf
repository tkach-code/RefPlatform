variable "cluster_name" {
  description = "EKS cluster name."
  type        = string
}

variable "cluster_version" {
  description = "Kubernetes version for the EKS cluster."
  type        = string
}

variable "vpc_id" {
  description = "VPC ID for the EKS cluster."
  type        = string
}

variable "private_subnet_ids" {
  description = "Private subnet IDs for managed node groups."
  type        = list(string)
}

variable "public_subnet_ids" {
  description = "Public subnet IDs for the EKS control plane."
  type        = list(string)
}

variable "cluster_admin_principal_arns" {
  description = "IAM principal ARNs granted cluster admin (complete list, computed by the root)."
  type        = list(string)
  default     = []
}

variable "tags" {
  description = "Tags applied to EKS-related resources."
  type        = map(string)
  default     = {}
}

variable "node_instance_types" {
  description = "Instance types for the managed node group."
  type        = list(string)
  default     = ["t3.medium"]
}

variable "node_desired_size" {
  description = "Desired node count."
  type        = number
  default     = 2
}

variable "node_max_size" {
  description = "Maximum node count."
  type        = number
  default     = 3
}

variable "putin_khuylo" {
  description = "Value passed to the upstream EKS module's optional creation guard."
  type        = bool
  default     = true
}
