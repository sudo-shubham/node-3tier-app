output "vpc_id" {
  value = module.node_3tier.vpc_id
}

output "eks_cluster_name" {
  value = module.node_3tier.eks_cluster_name
}

output "rds_endpoint" {
  value = module.node_3tier.rds_endpoint
}

output "cloudfront_domain" {
  value = module.node_3tier.cloudfront_domain
}

output "argocd_server_hostname" {
  value = module.node_3tier.argocd_server_hostname
}

output "github_actions_access_key_id" {
  value = module.node_3tier.github_actions_access_key_id
}

output "github_actions_secret_access_key" {
  value     = module.node_3tier.github_actions_secret_access_key
  sensitive = true
}
