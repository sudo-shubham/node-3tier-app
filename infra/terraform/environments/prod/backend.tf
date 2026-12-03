terraform {
  backend "s3" {
    bucket       = "node-3tier-tfstate-<AWS_ACCOUNT_ID>"
    key          = "prod/terraform.tfstate"
    region       = "ap-southeast-2"
    encrypt      = true
    use_lockfile = true
  }
}
