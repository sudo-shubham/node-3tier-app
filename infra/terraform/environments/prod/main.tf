module "node_3tier" {
  source = "../../modules/node-3tier"

  project_name               = var.project_name
  environment                = var.environment
  aws_region                 = var.aws_region
  vpc_cidr                   = var.vpc_cidr
  availability_zones         = var.availability_zones
  eks_node_instance_type     = var.eks_node_instance_type
  db_name                    = var.db_name
  db_username                = var.db_username
  db_password                = var.db_password
  db_multi_az                = var.db_multi_az
  alb_origin_domain          = var.alb_origin_domain
  enable_argocd              = var.enable_argocd
  enable_monitoring_operator = var.enable_monitoring_operator
  enable_eks_addons          = var.enable_eks_addons
  git_repo_url               = var.git_repo_url
  git_target_revision        = var.git_target_revision
}
