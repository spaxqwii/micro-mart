# Single ingress for all apps
resource "kubernetes_ingress_v1" "micro_mart" {
  metadata {
    name      = "micro-mart-ingress"
    namespace = "default"
    annotations = {
      "kubernetes.io/ingress.class" = "nginx"
      "nginx.ingress.kubernetes.io/rewrite-target" = "/$2"
      "nginx.ingress.kubernetes.io/ssl-redirect" = "false"
    }
  }

  spec {
    rule {
      host = "micro-mart.local"  # Or use IP directly
      http {
        # Cart service
        path {
          path      = "/cart(/|$)(.*)"
          path_type = "ImplementationSpecific"
          backend {
            service {
              name = "cart-service"
              port { number = 80 }
            }
          }
        }
        
        # Product service
        path {
          path      = "/products(/|$)(.*)"
          path_type = "ImplementationSpecific"
          backend {
            service {
              name = "product-service"
              port { number = 80 }
            }
          }
        }
        
        # Jenkins
        path {
          path      = "/jenkins(/|$)(.*)"
          path_type = "ImplementationSpecific"
          backend {
            service {
              name = "jenkins"
              port { number = 8080 }
            }
          }
        }
        
        # Grafana
        path {
          path      = "/grafana(/|$)(.*)"
          path_type = "ImplementationSpecific"
          backend {
            service {
              name = "grafana"
              port { number = 80 }
            }
          }
        }
        
        # Prometheus
        path {
          path      = "/prometheus(/|$)(.*)"
          path_type = "ImplementationSpecific"
          backend {
            service {
              name = "prometheus-kube-prometheus-prometheus"  # Default Prometheus service name
              port { number = 9090 }
            }
          }
        }
        
        # Alertmanager
        path {
          path      = "/alertmanager(/|$)(.*)"
          path_type = "ImplementationSpecific"
          backend {
            service {
              name = "prometheus-kube-prometheus-alertmanager"  # Default Alertmanager service name
              port { number = 9093 }
            }
          }
        }
      }
    }
  }
  
  depends_on = [helm_release.ingress_nginx]
}