# Prometheus Operator stack: Prometheus Operator + Prometheus + Alertmanager + Grafana
resource "helm_release" "kube_prometheus_stack" {
  count            = var.enable_monitoring_operator ? 1 : 0
  name             = "kube-prometheus-stack"
  repository       = "https://prometheus-community.github.io/helm-charts"
  chart            = "kube-prometheus-stack"
  version          = "65.1.1"
  namespace        = "monitoring"
  create_namespace = true

  values = [
    yamlencode({
      prometheus = {
        prometheusSpec = {
          retention = "7d"
          serviceMonitorSelectorNilUsesHelmValues = false
          ruleSelectorNilUsesHelmValues           = false
        }
      }
      alertmanager = {
        enabled = true
        alertmanagerSpec = {
          retention = "120h"
        }
      }
      grafana = {
        enabled       = true
        adminPassword = var.grafana_admin_password
        sidecar = {
          dashboards = {
            enabled = true
          }
          datasources = {
            enabled = true
          }
        }
      }
    })
  ]

  depends_on = [aws_eks_node_group.main]
}
