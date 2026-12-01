output "vpc_id" {
  description = "VPC ID"
  value       = aws_vpc.main.id
}

output "eks_cluster_name" {
  description = "EKS Cluster Name"
  value       = aws_eks_cluster.main.name
}

output "rds_endpoint" {
  description = "Private RDS PostgreSQL endpoint"
  value       = aws_db_instance.postgres.endpoint
}

output "ecr_web_url" {
  description = "ECR repository URL for web tier"
  value       = aws_ecr_repository.web.repository_url
}

output "ecr_api_url" {
  description = "ECR repository URL for api tier"
  value       = aws_ecr_repository.api.repository_url
}

output "cloudfront_domain" {
  description = "CloudFront CDN distribution domain name"
  value       = aws_cloudfront_distribution.cdn.domain_name
}

output "eks_cluster_endpoint" {
  description = "EKS API server endpoint"
  value       = aws_eks_cluster.main.endpoint
}

output "eks_cluster_ca" {
  description = "EKS cluster certificate authority data"
  value       = aws_eks_cluster.main.certificate_authority[0].data
}

output "github_actions_access_key_id" {
  description = "IAM access key ID for GitHub Actions ECR push"
  value       = aws_iam_access_key.github_actions.id
}

output "github_actions_secret_access_key" {
  description = "IAM secret access key for GitHub Actions ECR push"
  value       = aws_iam_access_key.github_actions.secret
  sensitive   = true
}

output "argocd_server_hostname" {
  description = "External hostname/URL for ArgoCD UI when enable_argocd is true"
  value       = var.enable_argocd ? "http://argocd-server.argocd.svc.cluster.local (exposed via ALB Ingress / LoadBalancer)" : "disabled"
}
