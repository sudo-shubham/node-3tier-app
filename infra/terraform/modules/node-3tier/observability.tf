# Centralized off-host log groups for all tiers
resource "aws_cloudwatch_log_group" "web" {
  name              = "/eks/${var.project_name}-${var.environment}/web"
  retention_in_days = 7
}

resource "aws_cloudwatch_log_group" "api" {
  name              = "/eks/${var.project_name}-${var.environment}/api"
  retention_in_days = 7
}

resource "aws_cloudwatch_log_group" "db_backup" {
  name              = "/eks/${var.project_name}-${var.environment}/db-backup"
  retention_in_days = 7
}

# Historical Metrics Dashboard
resource "aws_cloudwatch_dashboard" "main" {
  dashboard_name = "${var.project_name}-${var.environment}-metrics"

  dashboard_body = jsonencode({
    widgets = [
      {
        type   = "metric"
        x      = 0
        y      = 0
        width  = 12
        height = 6
        properties = {
          title   = "RDS PostgreSQL CPU & Connections"
          region  = var.aws_region
          metrics = [
            ["AWS/RDS", "CPUUtilization", "DBInstanceIdentifier", aws_db_instance.postgres.id],
            ["AWS/RDS", "DatabaseConnections", "DBInstanceIdentifier", aws_db_instance.postgres.id]
          ]
          period = 300
          stat   = "Average"
        }
      },
      {
        type   = "metric"
        x      = 12
        y      = 0
        width  = 12
        height = 6
        properties = {
          title   = "CloudFront Requests & 5xx Error Rate"
          region  = "us-east-1"
          metrics = [
            ["AWS/CloudFront", "Requests", "DistributionId", aws_cloudfront_distribution.cdn.id, "Region", "Global"],
            ["AWS/CloudFront", "5xxErrorRate", "DistributionId", aws_cloudfront_distribution.cdn.id, "Region", "Global"]
          ]
          period = 300
          stat   = "Sum"
        }
      }
    ]
  })
}

# Alarm for RDS CPU bottleneck
resource "aws_cloudwatch_metric_alarm" "rds_high_cpu" {
  alarm_name          = "${var.project_name}-${var.environment}-rds-high-cpu"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "CPUUtilization"
  namespace           = "AWS/RDS"
  period              = 300
  statistic           = "Average"
  threshold           = 80
  alarm_description   = "Triggers when RDS PostgreSQL CPU exceeds 80%"

  dimensions = {
    DBInstanceIdentifier = aws_db_instance.postgres.id
  }
}
