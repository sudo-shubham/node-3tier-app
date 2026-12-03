data "aws_caller_identity" "current" {}

# Container Registries for Web & API tiers
resource "aws_ecr_repository" "web" {
  name                 = var.ecr_web_repository_name != "" ? var.ecr_web_repository_name : "${var.project_name}-web"
  image_tag_mutability = "MUTABLE"
  force_delete         = true

  image_scanning_configuration {
    scan_on_push = true
  }
}

resource "aws_ecr_repository" "api" {
  name                 = var.ecr_api_repository_name != "" ? var.ecr_api_repository_name : "${var.project_name}-api"
  image_tag_mutability = "MUTABLE"
  force_delete         = true

  image_scanning_configuration {
    scan_on_push = true
  }
}

# CloudFront CDN for geo-distributed Web & API delivery
resource "aws_cloudfront_distribution" "cdn" {
  enabled             = true
  comment             = "${var.project_name}-${var.environment} CDN"
  price_class         = "PriceClass_100"
  default_root_object = ""

  origin {
    domain_name = var.alb_origin_domain
    origin_id   = "eks-alb-origin"

    custom_origin_config {
      http_port              = 80
      https_port             = 443
      origin_protocol_policy = "http-only"
      origin_ssl_protocols   = ["TLSv1.2"]
    }
  }

  # Default behavior -> Web tier (cache static assets, forward dynamic)
  default_cache_behavior {
    allowed_methods        = ["DELETE", "GET", "HEAD", "OPTIONS", "PATCH", "POST", "PUT"]
    cached_methods         = ["GET", "HEAD"]
    target_origin_id       = "eks-alb-origin"
    viewer_protocol_policy = "redirect-to-https"
    min_ttl                = 0
    default_ttl            = 60
    max_ttl                = 3600

    forwarded_values {
      query_string = true
      cookies {
        forward = "all"
      }
    }
  }

  # API tier behavior -> bypass cache, forward all headers/queries
  ordered_cache_behavior {
    path_pattern           = "/api/*"
    allowed_methods        = ["DELETE", "GET", "HEAD", "OPTIONS", "PATCH", "POST", "PUT"]
    cached_methods         = ["GET", "HEAD"]
    target_origin_id       = "eks-alb-origin"
    viewer_protocol_policy = "redirect-to-https"
    min_ttl                = 0
    default_ttl            = 0
    max_ttl                = 0

    forwarded_values {
      query_string = true
      headers      = ["*"]
      cookies {
        forward = "all"
      }
    }
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  viewer_certificate {
    cloudfront_default_certificate = true
  }
}
