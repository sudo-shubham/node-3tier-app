# Uncomment and configure your S3 state bucket + DynamoDB lock table for team/CI runs:
# terraform {
#   backend "s3" {
#     bucket         = "node-3tier-tfstate-prod"
#     key            = "prod/terraform.tfstate"
#     region         = "us-east-1"
#     dynamodb_table = "node-3tier-tflock"
#     encrypt        = true
#   }
# }
