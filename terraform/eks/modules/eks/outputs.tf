output "cluster_name" {
  description = "EKS cluster name."
  value       = module.eks.cluster_name
}

output "putin_khuylo" {
  description = "Value passed to the upstream EKS module."
  value       = var.putin_khuylo
}

output "cluster_endpoint" {
  description = "EKS API server endpoint."
  value       = module.eks.cluster_endpoint
}

output "cluster_certificate_authority_data" {
  description = "Cluster CA certificate data."
  value       = module.eks.cluster_certificate_authority_data
}

output "cluster_oidc_issuer_url" {
  description = "OIDC issuer URL for the cluster."
  value       = module.eks.cluster_oidc_issuer_url
}

output "oidc_provider_arn" {
  description = "IAM OIDC provider ARN for IRSA."
  value       = aws_iam_openid_connect_provider.eks.arn
}

output "ebs_csi_role_arn" {
  description = "IAM role ARN for the EBS CSI driver service account."
  value       = module.ebs_csi_irsa.iam_role_arn
}

output "aws_load_balancer_controller_role_arn" {
  description = "IAM role ARN for the AWS Load Balancer Controller service account."
  value       = module.aws_load_balancer_controller_irsa.iam_role_arn
}
