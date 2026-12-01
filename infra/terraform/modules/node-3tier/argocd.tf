# ArgoCD GitOps controller — installed via Terraform (the ONLY workload not managed by ArgoCD)
resource "helm_release" "argocd" {
  count            = var.enable_argocd ? 1 : 0
  name             = "argocd"
  repository       = "https://argoproj.github.io/argo-helm"
  chart            = "argo-cd"
  version          = "10.20.2"
  namespace        = "argocd"
  create_namespace = true
  timeout          = 600

  values = [
    yamlencode({
      global = {
        domain = ""
      }
      server = {
        service = {
          type = "ClusterIP"
        }
        ingress = {
          enabled          = true
          ingressClassName = "alb"
          annotations = {
            "alb.ingress.kubernetes.io/scheme"           = "internet-facing"
            "alb.ingress.kubernetes.io/target-type"      = "ip"
            "alb.ingress.kubernetes.io/healthcheck-path" = "/healthz"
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

# ---------------------------------------------------------------------------
# Bootstrap App-of-Apps — points ArgoCD to infra/argocd/ in the Git repo,
# where cluster-addons.yaml and cluster-application.yaml ApplicationSets live.
# ---------------------------------------------------------------------------
resource "helm_release" "argocd_apps" {
  count      = var.enable_argocd ? 1 : 0
  name       = "${var.project_name}-argocd-apps"
  repository = "https://argoproj.github.io/argo-helm"
  chart      = "argocd-apps"
  version    = "2.0.2"
  namespace  = "argocd"

  values = [
    yamlencode({
      applications = {
        "root-apps" = {
          namespace = "argocd"
          project   = "default"
          source = {
            repoURL        = var.git_repo_url
            targetRevision = var.git_target_revision
            path           = "infra/argocd"
          }
          destination = {
            server    = "https://kubernetes.default.svc"
            namespace = "argocd"
          }
          syncPolicy = {
            automated = {
              prune    = true
              selfHeal = true
            }
          }
        }
      }
    })
  ]

  depends_on = [helm_release.argocd]
}
