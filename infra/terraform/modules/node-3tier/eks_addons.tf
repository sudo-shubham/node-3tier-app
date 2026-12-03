# OIDC provider for IRSA (IAM Roles for Service Accounts)
data "tls_certificate" "eks" {
  count = var.enable_eks_addons ? 1 : 0
  url   = aws_eks_cluster.main.identity[0].oidc[0].issuer
}

resource "aws_iam_openid_connect_provider" "eks" {
  count           = var.enable_eks_addons ? 1 : 0
  client_id_list  = ["sts.amazonaws.com"]
  thumbprint_list = [data.tls_certificate.eks[0].certificates[0].sha1_fingerprint]
  url             = aws_eks_cluster.main.identity[0].oidc[0].issuer
}

# ---------------------------------------------------------------------------
# IAM Role (IRSA) for AWS Load Balancer Controller
# The actual Helm install is done by ArgoCD (see argocd.tf)
# ---------------------------------------------------------------------------
resource "aws_iam_role" "alb_controller" {
  count = var.enable_eks_addons ? 1 : 0
  name  = "${var.project_name}-${var.environment}-alb-controller-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = aws_iam_openid_connect_provider.eks[0].arn }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "${replace(aws_iam_openid_connect_provider.eks[0].url, "https://", "")}:sub" = "system:serviceaccount:kube-system:aws-load-balancer-controller"
        }
      }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "alb_controller" {
  count      = var.enable_eks_addons ? 1 : 0
  role       = aws_iam_role.alb_controller[0].name
  policy_arn = "arn:aws:iam::aws:policy/ElasticLoadBalancingFullAccess"
}

resource "aws_iam_role_policy_attachment" "alb_controller_ec2" {
  count      = var.enable_eks_addons ? 1 : 0
  role       = aws_iam_role.alb_controller[0].name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEC2FullAccess"
}

# ---------------------------------------------------------------------------
# IAM Role (IRSA) for Fluent Bit → CloudWatch Logs
# The actual Helm install is done by ArgoCD (see argocd.tf)
# ---------------------------------------------------------------------------
resource "aws_iam_role" "fluent_bit" {
  count = var.enable_eks_addons ? 1 : 0
  name  = "${var.project_name}-${var.environment}-fluent-bit-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = aws_iam_openid_connect_provider.eks[0].arn }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "${replace(aws_iam_openid_connect_provider.eks[0].url, "https://", "")}:sub" = "system:serviceaccount:kube-system:aws-for-fluent-bit"
        }
      }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "fluent_bit" {
  count      = var.enable_eks_addons ? 1 : 0
  role       = aws_iam_role.fluent_bit[0].name
  policy_arn = "arn:aws:iam::aws:policy/CloudWatchLogsFullAccess"
}

# ---------------------------------------------------------------------------
# IAM Role (IRSA) for External Secrets Operator -> AWS Secrets Manager
# ---------------------------------------------------------------------------
resource "aws_iam_role" "external_secrets" {
  count = var.enable_eks_addons ? 1 : 0
  name  = "${var.project_name}-${var.environment}-external-secrets-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = aws_iam_openid_connect_provider.eks[0].arn }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "${replace(aws_iam_openid_connect_provider.eks[0].url, "https://", "")}:sub" = "system:serviceaccount:${var.environment}:${var.project_name}-${var.environment}-eso"
        }
      }
    }]
  })
}

resource "aws_iam_role_policy" "external_secrets" {
  count = var.enable_eks_addons ? 1 : 0
  name  = "${var.project_name}-${var.environment}-external-secrets-policy"
  role  = aws_iam_role.external_secrets[0].id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "secretsmanager:GetSecretValue",
        "secretsmanager:DescribeSecret",
      ]
      Resource = [aws_secretsmanager_secret.db_credentials.arn]
    }]
  })
}
