# app-ingress.tf - Single ingress for all apps

resource "kubernetes_ingress_v1" "micro_mart" {
  metadata {
    name      = "micro-mart-ingress"
    namespace = data.kubernetes_namespace.micro_mart.metadata[0].name  # ✅ Use micro-mart 
    annotations = {
      "kubernetes.io/ingress.class" = "nginx"
      "nginx.ingress.kubernetes.io/rewrite-target" = "/$2"
      "nginx.ingress.kubernetes.io/ssl-redirect" = "false"
      "nginx.ingress.kubernetes.io/proxy-body-size" = "50m"
      "nginx.ingress.kubernetes.io/proxy-read-timeout" = "3600"
      "nginx.ingress.kubernetes.io/proxy-send-timeout" = "3600"
    }
  }

  spec {
    rule {
      host = "micro-mart.local"
      http {
        # Cart service
        path {
          path      = "/cart(/|$)(.*)"
          path_type = "ImplementationSpecific"
          backend {
            service {
              name = "cart-service"
              port {
                number = 80
              }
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
              port {
                number = 80
              }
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
              port {
                number = 80
              }
            }
          }
        }
        
        # Prometheus
        path {
          path      = "/prometheus(/|$)(.*)"
          path_type = "ImplementationSpecific"
          backend {
            service {
              name = "prometheus"
              port {
                number = 9090
              }
            }
          }
        }
        
        # Alertmanager (if installed)
        path {
          path      = "/alertmanager(/|$)(.*)"
          path_type = "ImplementationSpecific"
          backend {
            service {
              name = "alertmanager"  # Comment out if not installed
              port {
                number = 9093
              }
            }
          }
        }
      }
    }
  }
  
  depends_on = [
    kubectl_manifest.ingress_nginx_service  # Now depends on kubectl_manifest
  ]
}