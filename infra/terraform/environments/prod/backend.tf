terraform {
  backend "s3" {
    bucket       = "node-3tier-tfstate-937370810720"
    key          = "prod/terraform.tfstate"
    region       = "ap-southeast-2"
    encrypt      = true
    use_lockfile = true
  }
}
