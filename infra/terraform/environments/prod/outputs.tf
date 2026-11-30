output "vpc_id" {
  value = module.node_3tier.vpc_id
}

output "eks_cluster_name" {
  value = module.node_3tier.eks_cluster_name
}

output "rds_endpoint" {
  value = module.node_3tier.rds_endpoint
}

output "backup_bucket" {
  value = module.node_3tier.backup_bucket
}

output "cloudfront_domain" {
  value = module.node_3tier.cloudfront_domain
}

output "argocd_server_hostname" {
  value = module.node_3tier.argocd_server_hostname
}
