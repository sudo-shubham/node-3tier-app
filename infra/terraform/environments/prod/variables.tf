variable "project_name" {
  type    = string
  default = "node-3tier"
}

variable "environment" {
  type    = string
  default = "prod"
}

variable "aws_region" {
  type    = string
  default = "ap-southeast-2"
}

variable "vpc_cidr" {
  type    = string
  default = "10.0.0.0/16"
}

variable "availability_zones" {
  type    = list(string)
  default = ["ap-southeast-2a", "ap-southeast-2b"]
}

variable "eks_node_instance_type" {
  type    = string
  default = "t3.small"
}

variable "db_name" {
  type    = string
  default = "appdb"
}

variable "db_username" {
  type    = string
  default = "appuser"
}

variable "db_password" {
  type      = string
  sensitive = true
  default   = "REPLACE_WITH_DB_PASSWORD"
}

variable "db_multi_az" {
  type    = bool
  default = false
}

variable "alb_origin_domain" {
  type    = string
  default = "alb.node-3tier.example.com"
}

variable "enable_argocd" {
  type    = bool
  default = true
}

variable "enable_monitoring_operator" {
  type    = bool
  default = true
}

variable "enable_eks_addons" {
  type    = bool
  default = true
}

variable "git_repo_url" {
  type    = string
  default = "git@git.toptal.com:screening-ops/Shubham-patel.git"
}

variable "git_target_revision" {
  type    = string
  default = "main"
}
