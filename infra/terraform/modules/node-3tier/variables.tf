variable "project_name" {
  description = "Project identifier used for resource naming"
  type        = string
  default     = "node-3tier"
}

variable "environment" {
  description = "Deployment environment (dev, staging, prod)"
  type        = string
  default     = "prod"
}

variable "aws_region" {
  description = "AWS region"
  type        = string
  default     = "ap-southeast-2"
}

variable "vpc_cidr" {
  description = "CIDR block for the VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "availability_zones" {
  description = "Two AZs for high availability"
  type        = list(string)
  default     = ["ap-southeast-2a", "ap-southeast-2b"]
}

variable "eks_node_instance_type" {
  description = "Cheapest viable EC2 instance type for EKS worker nodes"
  type        = string
  default     = "t3.small"
}

variable "db_name" {
  description = "PostgreSQL database name"
  type        = string
  default     = "appdb"
}

variable "db_username" {
  description = "PostgreSQL master username"
  type        = string
  default     = "appuser"
}

variable "db_password" {
  description = "PostgreSQL master password (provide via TF_VAR_db_password)"
  type        = string
  sensitive   = true
}

variable "db_multi_az" {
  description = "Enable Multi-AZ RDS (false keeps db.t3.micro Free Tier eligible)"
  type        = bool
  default     = false
}

variable "alb_origin_domain" {
  description = "ALB DNS name used as CloudFront origin"
  type        = string
  default     = "alb.node-3tier.example.com"
}

variable "enable_argocd" {
  description = "Deploy ArgoCD and GitOps Application onto EKS"
  type        = bool
  default     = true
}

variable "git_repo_url" {
  description = "Git repository URL watched by ArgoCD"
  type        = string
  default     = "https://github.com/sudo-shubham/aws-eks-gitops-3tier.git"
}

variable "git_target_revision" {
  description = "Git branch or tag watched by ArgoCD"
  type        = string
  default     = "main"
}

variable "enable_eks_addons" {
  description = "Create OIDC provider and IRSA roles for EKS add-ons (ALB controller, Fluent Bit). Helm installs are managed by ArgoCD."
  type        = bool
  default     = true
}

variable "ecr_web_repository_name" {
  description = "Optional custom ECR repository name for web tier (defaults to <project_name>-web)"
  type        = string
  default     = ""
}

variable "ecr_api_repository_name" {
  description = "Optional custom ECR repository name for api tier (defaults to <project_name>-api)"
  type        = string
  default     = ""
}
