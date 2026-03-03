# ingress.tf
resource "helm_release" "ingress_nginx" {
  name       = "ingress-nginx"
  namespace  = "ingress-nginx"
  repository = "https://kubernetes.github.io/ingress-nginx"
  chart      = "ingress-nginx"
  version    = "4.8.0"
  
  create_namespace = true
  
  values = [
    <<-YAML
    controller:
      service:
        type: LoadBalancer
        annotations:
          metallb.universe.tf/address-pool: production-pool
      
      # Production settings
      replicaCount: 2
      
      resources:
        requests:
          cpu: 100m
          memory: 256Mi
        limits:
          cpu: 500m
          memory: 512Mi
      
      # Security
      allowSnippetAnnotations: false
      
      # Metrics
      metrics:
        enabled: true
        serviceMonitor:
          enabled: true
    YAML
  ]
  
  depends_on = [kubectl_manifest.l2_advertisement]
}