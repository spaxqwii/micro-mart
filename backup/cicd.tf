# cicd.tf - Working Jenkins with PVC and permission fix
resource "kubernetes_namespace" "jenkins" {
  metadata {
    name = "jenkins"
  }
}

# PVC for Jenkins data
data "kubernetes_persistent_volume_claim" "jenkins" {
  metadata {
    name      = "jenkins-pvc"
    namespace = data.kubernetes_namespace.jenkins.metadata[0].name
  }
}

# Jenkins Deployment
resource "kubernetes_deployment" "jenkins" {
  metadata {
    name      = "jenkins"
    namespace = kubernetes_namespace.jenkins.metadata[0].name
    labels = {
      app = "jenkins"
    }
  }

  spec {
    replicas = 1

    selector {
      match_labels = {
        app = "jenkins"
      }
    }

    template {
      metadata {
        labels = {
          app = "jenkins"
        }
      }

      spec {
        # Init container to fix permissions - CRITICAL!
        init_container {
          name    = "fix-permissions"
          image   = "busybox:latest"
          command = ["sh", "-c", "chown -R 1000:1000 /var/jenkins_home && chmod -R 755 /var/jenkins_home"]
          
          security_context {
            run_as_user = 0
          }
          
          volume_mount {
            name       = "jenkins-home"
            mount_path = "/var/jenkins_home"
          }
        }

        # Run as Jenkins user (UID 1000)
        security_context {
          run_as_user = 1000
          fs_group    = 1000
        }

        container {
          name  = "jenkins"
          image = "jenkins/jenkins:lts-jdk11"
          
          port {
            container_port = 8080
            name           = "http"
          }
          
          port {
            container_port = 50000
            name           = "agent"
          }

          env {
            name  = "JAVA_OPTS"
            value = "-Djenkins.install.runSetupWizard=false -Djava.awt.headless=true"
          }

          env {
            name  = "JENKINS_ADMIN_ID"
            value = "admin"
          }

          env {
            name  = "JENKINS_ADMIN_PASSWORD"
            value = var.jenkins_password
          }

          resources {
            requests = {
              memory = "1Gi"
              cpu    = "500m"
            }
            limits = {
              memory = "2Gi"
              cpu    = "1000m"
            }
          }

          volume_mount {
            name       = "jenkins-home"
            mount_path = "/var/jenkins_home"
          }

          liveness_probe {
            http_get {
              path = "/login"
              port = 8080
            }
            initial_delay_seconds = 90
            period_seconds        = 10
            timeout_seconds       = 5
            failure_threshold     = 5
          }

          readiness_probe {
            http_get {
              path = "/login"
              port = 8080
            }
            initial_delay_seconds = 60
            period_seconds        = 10
            timeout_seconds       = 5
            failure_threshold     = 3
          }
        }

        volume {
          name = "jenkins-home"
          persistent_volume_claim {
            claim_name = data.kubernetes_persistent_volume_claim.jenkins.metadata[0].name
          }
        }
      }
    }
  }

  depends_on = [data.kubernetes_persistent_volume_claim.jenkins]
}

# Jenkins Service (ClusterIP)
resource "kubernetes_service" "jenkins" {
  metadata {
    name      = "jenkins"
    namespace = data.kubernetes_namespace.jenkins.metadata[0].name
  }

  spec {
    selector = {
      app = "jenkins"
    }

    port {
      name        = "http"
      port        = 8080
      target_port = 8080
    }

    port {
      name        = "agent"
      port        = 50000
      target_port = 50000
    }

    type = "ClusterIP"
  }

  depends_on = [kubernetes_deployment.jenkins]
}

# Jenkins Ingress (via NGINX)
resource "kubernetes_ingress_v1" "jenkins" {
  metadata {
    name      = "jenkins-ingress"
    namespace = kubernetes_namespace.jenkins.metadata[0].name
    annotations = {
      "kubernetes.io/ingress.class"                = "nginx"
      "nginx.ingress.kubernetes.io/rewrite-target" = "/"
      "nginx.ingress.kubernetes.io/proxy-body-size" = "50m"
      "nginx.ingress.kubernetes.io/proxy-read-timeout" = "3600"
      "nginx.ingress.kubernetes.io/proxy-send-timeout" = "3600"
    }
  }

  spec {
    rule {
      http {
        path {
          path      = "/jenkins"
          path_type = "Prefix"
          backend {
            service {
              name = kubernetes_service.jenkins.metadata[0].name
              port {
                number = 8080
              }
            }
          }
        }
      }
    }
  }

  depends_on = [
    kubernetes_service.jenkins,
    helm_release.ingress_nginx  # Reference your NGINX ingress controller
  ]
}