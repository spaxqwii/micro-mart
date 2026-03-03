# monitoring.tf - Fixed to use DATA sources
resource "helm_release" "prometheus" {
  name       = "prometheus"
  repository = "https://prometheus-community.github.io/helm-charts"
  chart      = "kube-prometheus-stack"
  namespace  = data.kubernetes_namespace.monitoring.metadata[0].name  # ✅ Use data source
  version    = "48.1.1"

  values = [
    <<-YAML
    prometheus:
      prometheusSpec:
        storageSpec:
          volumeClaimTemplate:
            spec:
              storageClassName: standard
              resources:
                requests:
                  storage: 10Gi
    grafana:
      enabled: false
    alertmanager:
      enabled: true
    YAML
  ]
  
  timeout = 600
  wait    = true
}

resource "helm_release" "grafana" {
  name       = "grafana"
  namespace  = data.kubernetes_namespace.monitoring.metadata[0].name  # ✅ Use data source
  repository = "https://grafana.github.io/helm-charts"
  chart      = "grafana"
  version    = "6.56.4"
  
  values = [
    <<-YAML
    service:
      type: ClusterIP
    ingress:
      enabled: false
    adminUser: admin
    adminPassword: ${var.grafana_password}
    datasources:
      datasources.yaml:
        apiVersion: 1
        datasources:
        - name: Prometheus
          type: prometheus
          url: http://prometheus-kube-prometheus-prometheus.monitoring.svc.cluster.local:9090
          access: proxy
          isDefault: true
    YAML
  ]
  
  timeout = 600
  wait    = true
}

# Data source for Grafana service
data "kubernetes_service" "grafana" {
  metadata {
    name      = "grafana"
    namespace = data.kubernetes_namespace.monitoring.metadata[0].name  # ✅ Use data source
  }
  
  depends_on = [helm_release.grafana]
}