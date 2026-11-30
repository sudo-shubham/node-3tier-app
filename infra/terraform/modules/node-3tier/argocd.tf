# ArgoCD GitOps controller installed on EKS via Helm
resource "helm_release" "argocd" {
  count            = var.enable_argocd ? 1 : 0
  name             = "argocd"
  repository       = "https://argoproj.github.io/argo-helm"
  chart            = "argo-cd"
  version          = "7.6.12"
  namespace        = "argocd"
  create_namespace = true

  values = [
    yamlencode({
      server = {
        service = {
          type = "LoadBalancer"
        }
        ingress = {
          enabled          = true
          ingressClassName = "alb"
          annotations = {
            "alb.ingress.kubernetes.io/scheme"      = "internet-facing"
            "alb.ingress.kubernetes.io/target-type" = "ip"
          }
        }
      }
      configs = {
        params = {
          "server.insecure" = true
        }
      }
    })
  ]

  depends_on = [aws_eks_node_group.main]
}

# ArgoCD Application deployed via argocd-apps Helm chart (works in a single terraform apply)
resource "helm_release" "node_3tier_app" {
  count      = var.enable_argocd ? 1 : 0
  name       = "${var.project_name}-argocd-app"
  repository = "https://argoproj.github.io/argo-helm"
  chart      = "argocd-apps"
  version    = "2.0.2"
  namespace  = "argocd"

  values = [
    yamlencode({
      applications = {
        "${var.project_name}-${var.environment}" = {
          namespace = "argocd"
          project   = "default"
          source = {
            repoURL        = var.git_repo_url
            targetRevision = var.git_target_revision
            path           = "infra/helm/node-3tier"
            helm = {
              valueFiles = ["values.yaml"]
              parameters = [
                { name = "global.environment", value = var.environment },
                { name = "database.host", value = aws_db_instance.postgres.address },
                { name = "database.name", value = var.db_name },
                { name = "database.user", value = var.db_username },
                { name = "backup.s3Bucket", value = aws_s3_bucket.backups.bucket }
              ]
            }
          }
          destination = {
            server    = "https://kubernetes.default.svc"
            namespace = var.environment
          }
          syncPolicy = {
            automated = {
              prune    = true
              selfHeal = true
            }
            syncOptions = ["CreateNamespace=true"]
          }
        }
      }
    })
  ]

  depends_on = [helm_release.argocd]
}
