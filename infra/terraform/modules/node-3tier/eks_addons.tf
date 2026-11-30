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

# IAM Role (IRSA) for AWS Load Balancer Controller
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

resource "helm_release" "aws_load_balancer_controller" {
  count      = var.enable_eks_addons ? 1 : 0
  name       = "aws-load-balancer-controller"
  repository = "https://aws.github.io/eks-charts"
  chart      = "aws-load-balancer-controller"
  version    = "1.9.2"
  namespace  = "kube-system"

  values = [
    yamlencode({
      clusterName = aws_eks_cluster.main.name
      region      = var.aws_region
      vpcId       = aws_vpc.main.id
      serviceAccount = {
        create = true
        name   = "aws-load-balancer-controller"
        annotations = {
          "eks.amazonaws.com/role-arn" = aws_iam_role.alb_controller[0].arn
        }
      }
    })
  ]

  depends_on = [aws_eks_node_group.main, aws_iam_role_policy_attachment.alb_controller]
}

# Metrics Server for Kubernetes HPA
resource "helm_release" "metrics_server" {
  count      = var.enable_eks_addons ? 1 : 0
  name       = "metrics-server"
  repository = "https://kubernetes-sigs.github.io/metrics-server/"
  chart      = "metrics-server"
  version    = "3.12.2"
  namespace  = "kube-system"

  depends_on = [aws_eks_node_group.main]
}

# Fluent Bit for shipping all pod logs off-host to CloudWatch Logs
resource "helm_release" "aws_for_fluent_bit" {
  count      = var.enable_eks_addons ? 1 : 0
  name       = "aws-for-fluent-bit"
  repository = "https://aws.github.io/eks-charts"
  chart      = "aws-for-fluent-bit"
  version    = "0.1.34"
  namespace  = "kube-system"

  values = [
    yamlencode({
      cloudWatchLogs = {
        enabled        = true
        region         = var.aws_region
        logGroupName   = aws_cloudwatch_log_group.web.name
        autoCreateGroup = true
      }
    })
  ]

  depends_on = [aws_eks_node_group.main]
}
