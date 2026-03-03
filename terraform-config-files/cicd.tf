# cicd.tf - Working Jenkins with PVC and permission fix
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
    namespace = data.kubernetes_namespace.jenkins.metadata[0].name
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

# ----------------------------------------------------------------------
# NGINX INGRESS CONTROLLER - Using kubectl_manifest instead of helm_release
# ----------------------------------------------------------------------

# Namespace for ingress controller

# ConfigMap for ingress controller
resource "kubectl_manifest" "ingress_nginx_configmap" {
  yaml_body = <<-YAML
  apiVersion: v1
  kind: ConfigMap
  metadata:
    name: ingress-nginx-controller
    namespace: ${data.kubernetes_namespace.ingress_nginx.metadata[0].name}
    labels:
      app.kubernetes.io/name: ingress-nginx
      app.kubernetes.io/instance: ingress-nginx
      app.kubernetes.io/managed-by: Terraform
      app.kubernetes.io/component: controller
  data:
    allow-snippet-annotations: "false"
    use-forwarded-headers: "true"
  YAML

  depends_on = [data.kubernetes_namespace.ingress_nginx]
}

# ServiceAccount for ingress controller
resource "kubectl_manifest" "ingress_nginx_serviceaccount" {
  yaml_body = <<-YAML
  apiVersion: v1
  kind: ServiceAccount
  metadata:
    name: ingress-nginx
    namespace: ${data.kubernetes_namespace.ingress_nginx.metadata[0].name}
    labels:
      app.kubernetes.io/name: ingress-nginx
      app.kubernetes.io/instance: ingress-nginx
      app.kubernetes.io/managed-by: Terraform
      app.kubernetes.io/component: controller
  YAML

  depends_on = [data.kubernetes_namespace.ingress_nginx]
}

# ClusterRole for ingress controller
resource "kubectl_manifest" "ingress_nginx_clusterrole" {
  yaml_body = <<-YAML
  apiVersion: rbac.authorization.k8s.io/v1
  kind: ClusterRole
  metadata:
    name: ingress-nginx
    labels:
      app.kubernetes.io/name: ingress-nginx
      app.kubernetes.io/instance: ingress-nginx
      app.kubernetes.io/managed-by: Terraform
      app.kubernetes.io/component: controller
  rules:
    - apiGroups: [""]
      resources: ["configmaps", "endpoints", "nodes", "pods", "secrets", "namespaces", "services", "events"]
      verbs: ["get", "list", "watch", "create", "update", "patch", "delete"]
    - apiGroups: ["networking.k8s.io"]
      resources: ["ingresses", "ingresses/status"]
      verbs: ["get", "list", "watch", "update"]
    - apiGroups: ["coordination.k8s.io"]
      resources: ["leases"]
      verbs: ["get", "list", "watch", "create", "update", "patch", "delete"]
    - apiGroups: ["discovery.k8s.io"]
      resources: ["endpointslices"]
      verbs: ["get", "list", "watch"]
    - apiGroups: [""]
      resources: ["services/status"]
      verbs: ["update", "patch"]
  YAML
}

# ClusterRoleBinding for ingress controller
resource "kubectl_manifest" "ingress_nginx_clusterrolebinding" {
  yaml_body = <<-YAML
  apiVersion: rbac.authorization.k8s.io/v1
  kind: ClusterRoleBinding
  metadata:
    name: ingress-nginx
    labels:
      app.kubernetes.io/name: ingress-nginx
      app.kubernetes.io/instance: ingress-nginx
      app.kubernetes.io/managed-by: Terraform
      app.kubernetes.io/component: controller
  roleRef:
    apiGroup: rbac.authorization.k8s.io
    kind: ClusterRole
    name: ingress-nginx
  subjects:
    - kind: ServiceAccount
      name: ingress-nginx
      namespace: ${data.kubernetes_namespace.ingress_nginx.metadata[0].name}
  YAML

  depends_on = [
    kubectl_manifest.ingress_nginx_serviceaccount,
    kubectl_manifest.ingress_nginx_clusterrole
  ]
}

# Role for ingress controller (namespace-scoped)
resource "kubectl_manifest" "ingress_nginx_role" {
  yaml_body = <<-YAML
  apiVersion: rbac.authorization.k8s.io/v1
  kind: Role
  metadata:
    name: ingress-nginx
    namespace: ${data.kubernetes_namespace.ingress_nginx.metadata[0].name}
    labels:
      app.kubernetes.io/name: ingress-nginx
      app.kubernetes.io/instance: ingress-nginx
      app.kubernetes.io/managed-by: Terraform
      app.kubernetes.io/component: controller
  rules:
    - apiGroups: [""]
      resources: ["events"]
      verbs: ["create", "patch", "update", "get", "list", "watch"]
  YAML

  depends_on = [data.kubernetes_namespace.ingress_nginx]
}

# RoleBinding for ingress controller
resource "kubectl_manifest" "ingress_nginx_rolebinding" {
  yaml_body = <<-YAML
  apiVersion: rbac.authorization.k8s.io/v1
  kind: RoleBinding
  metadata:
    name: ingress-nginx
    namespace: ${data.kubernetes_namespace.ingress_nginx.metadata[0].name}
    labels:
      app.kubernetes.io/name: ingress-nginx
      app.kubernetes.io/instance: ingress-nginx
      app.kubernetes.io/managed-by: Terraform
      app.kubernetes.io/component: controller
  roleRef:
    apiGroup: rbac.authorization.k8s.io
    kind: Role
    name: ingress-nginx
  subjects:
    - kind: ServiceAccount
      name: ingress-nginx
      namespace: ${data.kubernetes_namespace.ingress_nginx.metadata[0].name}
  YAML

  depends_on = [
    kubectl_manifest.ingress_nginx_serviceaccount,
    kubectl_manifest.ingress_nginx_role
  ]
}

# Deployment for ingress controller
resource "kubectl_manifest" "ingress_nginx_deployment" {
  yaml_body = <<-YAML
  apiVersion: apps/v1
  kind: Deployment
  metadata:
    name: ingress-nginx-controller
    namespace: ${data.kubernetes_namespace.ingress_nginx.metadata[0].name}
    labels:
      app.kubernetes.io/name: ingress-nginx
      app.kubernetes.io/instance: ingress-nginx
      app.kubernetes.io/managed-by: Terraform
      app.kubernetes.io/component: controller
  spec:
    replicas: 1
    selector:
      matchLabels:
        app.kubernetes.io/name: ingress-nginx
        app.kubernetes.io/instance: ingress-nginx
        app.kubernetes.io/component: controller
    template:
      metadata:
        labels:
          app.kubernetes.io/name: ingress-nginx
          app.kubernetes.io/instance: ingress-nginx
          app.kubernetes.io/component: controller
      spec:
        serviceAccountName: ingress-nginx
        containers:
          - name: controller
            image: registry.k8s.io/ingress-nginx/controller:v1.10.1
            args:
              - /nginx-ingress-controller
              - --election-id=ingress-nginx-leader
              - --controller-class=k8s.io/ingress-nginx
              - --ingress-class=nginx
              - --configmap=$(POD_NAMESPACE)/ingress-nginx-controller
              - --publish-service=$(POD_NAMESPACE)/ingress-nginx-controller # ✅ publishes the LoadBalancer IP:
              - --validating-webhook=:8443
              - --validating-webhook-certificate=/usr/local/certificates/cert
              - --validating-webhook-key=/usr/local/certificates/key
              - --watch-ingress-without-class=true
            securityContext:
              allowPrivilegeEscalation: true
              capabilities:
                drop: ["ALL"]
                add: ["NET_BIND_SERVICE"]
              runAsUser: 101
            env:
              - name: POD_NAME
                valueFrom:
                  fieldRef:
                    fieldPath: metadata.name
              - name: POD_NAMESPACE
                valueFrom:
                  fieldRef:
                    fieldPath: metadata.namespace
            ports:
              - name: http
                containerPort: 80
                protocol: TCP
              - name: https
                containerPort: 443
                protocol: TCP
              - name: webhook
                containerPort: 8443
                protocol: TCP
            livenessProbe:
              httpGet:
                path: /healthz
                port: 10254
                scheme: HTTP
              initialDelaySeconds: 10
              periodSeconds: 10
              timeoutSeconds: 5
            readinessProbe:
              httpGet:
                path: /healthz
                port: 10254
                scheme: HTTP
              initialDelaySeconds: 10
              periodSeconds: 10
              timeoutSeconds: 5
            resources:
              requests:
                cpu: 100m
                memory: 256Mi
              limits:
                cpu: 500m
                memory: 512Mi
            volumeMounts:
              - name: webhook-cert
                mountPath: /usr/local/certificates
                readOnly: true
        volumes:
          - name: webhook-cert
            secret:
              secretName: ingress-nginx-admission
  YAML

  depends_on = [
    kubectl_manifest.ingress_nginx_configmap,
    kubectl_manifest.ingress_nginx_clusterrolebinding,
    kubectl_manifest.ingress_nginx_rolebinding
  ]
}

# LoadBalancer Service for ingress controller
resource "kubectl_manifest" "ingress_nginx_service" {
  yaml_body = <<-YAML
  apiVersion: v1
  kind: Service
  metadata:
    name: ingress-nginx-controller
    namespace: ${data.kubernetes_namespace.ingress_nginx.metadata[0].name}
    labels:
      app.kubernetes.io/name: ingress-nginx
      app.kubernetes.io/instance: ingress-nginx
      app.kubernetes.io/managed-by: Terraform
      app.kubernetes.io/component: controller
    annotations:
      metallb.universe.tf/address-pool: production-pool
  spec:
    type: LoadBalancer
    ports:
      - name: http
        port: 80
        protocol: TCP
        targetPort: http
      - name: https
        port: 443
        protocol: TCP
        targetPort: https
    selector:
      app.kubernetes.io/name: ingress-nginx
      app.kubernetes.io/instance: ingress-nginx
      app.kubernetes.io/component: controller
  YAML

  depends_on = [kubectl_manifest.ingress_nginx_deployment]
}

# Admission webhook for ingress controller
resource "kubectl_manifest" "ingress_nginx_admission" {
  yaml_body = <<-YAML
  apiVersion: admissionregistration.k8s.io/v1
  kind: ValidatingWebhookConfiguration
  metadata:
    name: ingress-nginx-admission
    labels:
      app.kubernetes.io/name: ingress-nginx
      app.kubernetes.io/instance: ingress-nginx
      app.kubernetes.io/managed-by: Terraform
      app.kubernetes.io/component: admission-webhook
  webhooks:
    - name: validate.nginx.ingress.kubernetes.io
      matchPolicy: Equivalent
      rules:
        - apiGroups:
            - networking.k8s.io
          apiVersions:
            - v1
          operations:
            - CREATE
            - UPDATE
          resources:
            - ingresses
      failurePolicy: Fail
      sideEffects: None
      admissionReviewVersions:
        - v1
      clientConfig:
        service:
          namespace: ${data.kubernetes_namespace.ingress_nginx.metadata[0].name}
          name: ingress-nginx-controller-admission
          path: /networking/v1/ingresses
  YAML

  depends_on = [kubectl_manifest.ingress_nginx_deployment]
}

# Admission service
resource "kubectl_manifest" "ingress_nginx_admission_service" {
  yaml_body = <<-YAML
  apiVersion: v1
  kind: Service
  metadata:
    name: ingress-nginx-controller-admission
    namespace: ${data.kubernetes_namespace.ingress_nginx.metadata[0].name}
    labels:
      app.kubernetes.io/name: ingress-nginx
      app.kubernetes.io/instance: ingress-nginx
      app.kubernetes.io/managed-by: Terraform
      app.kubernetes.io/component: controller
  spec:
    type: ClusterIP
    ports:
      - name: https-webhook
        port: 443
        targetPort: webhook
    selector:
      app.kubernetes.io/name: ingress-nginx
      app.kubernetes.io/instance: ingress-nginx
      app.kubernetes.io/component: controller
  YAML

  depends_on = [kubectl_manifest.ingress_nginx_deployment]
}

# ----------------------------------------------------------------------
# JENKINS INGRESS - Using the kubectl_manifest ingress controller
# ----------------------------------------------------------------------

# Jenkins Ingress (via NGINX)
resource "kubernetes_ingress_v1" "jenkins" {
  metadata {
    name      = "jenkins-ingress"
    namespace = data.kubernetes_namespace.jenkins.metadata[0].name
    annotations = {
      "kubernetes.io/ingress.class"                = "nginx"
      "nginx.ingress.kubernetes.io/use-regex"          = "true"          # ← ADD THIS (critical for /(.*))
      "nginx.ingress.kubernetes.io/proxy-body-size" = "50m"
      "nginx.ingress.kubernetes.io/proxy-read-timeout" = "3600"
      "nginx.ingress.kubernetes.io/proxy-send-timeout" = "3600"
    }
  }

  spec {

     ingress_class_name = "nginx" # using ingress_class_name instead of annotations
    rule {
      host = "jenkins.local"
      http {
        path {
          path      = "/"
          path_type = "ImplementationSpecific"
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
    kubectl_manifest.ingress_nginx_service  # Now depends on kubectl_manifest instead of helm_release
  ]
}

# Data source to get the LoadBalancer IP
data "kubernetes_service" "ingress_nginx" {
  metadata {
    name      = "ingress-nginx-controller"
    namespace = data.kubernetes_namespace.ingress_nginx.metadata[0].name
  }
  
  depends_on = [kubectl_manifest.ingress_nginx_service]
}

# Role for Jenkins namespace - Allow events and service discovery
resource "kubectl_manifest" "ingress_nginx_jenkins_role" {
  yaml_body = <<-YAML
  apiVersion: rbac.authorization.k8s.io/v1
  kind: Role
  metadata:
    name: ingress-nginx
    namespace: ${data.kubernetes_namespace.jenkins.metadata[0].name}
    labels:
      app.kubernetes.io/name: ingress-nginx
      app.kubernetes.io/instance: ingress-nginx
      app.kubernetes.io/managed-by: Terraform
  rules:
    - apiGroups: [""]
      resources: ["events", "services", "endpoints", "pods", "configmaps"]
      verbs: ["get", "list", "watch", "create", "update", "patch"]
    - apiGroups: [""]
      resources: ["events"]
      verbs: ["create", "patch", "update", "get", "list", "watch"]
  YAML

  depends_on = [data.kubernetes_namespace.jenkins]
}

# RoleBinding for Jenkins namespace
resource "kubectl_manifest" "ingress_nginx_jenkins_rolebinding" {
  yaml_body = <<-YAML
  apiVersion: rbac.authorization.k8s.io/v1
  kind: RoleBinding
  metadata:
    name: ingress-nginx
    namespace: ${data.kubernetes_namespace.jenkins.metadata[0].name}
    labels:
      app.kubernetes.io/name: ingress-nginx
      app.kubernetes.io/instance: ingress-nginx
      app.kubernetes.io/managed-by: Terraform
  roleRef:
    apiGroup: rbac.authorization.k8s.io
    kind: Role
    name: ingress-nginx
  subjects:
    - kind: ServiceAccount
      name: ingress-nginx
      namespace: ${data.kubernetes_namespace.ingress_nginx.metadata[0].name}
  YAML

  depends_on = [
    kubectl_manifest.ingress_nginx_jenkins_role,
    kubectl_manifest.ingress_nginx_serviceaccount
  ]
}