# monitoring.tf - Using kubectl_manifest instead of Helm

# ----------------------------------------------------------------------
# PROMETHEUS STACK - Using kubectl_manifest
# ----------------------------------------------------------------------

# ALTERNATIVE: Use the kube-prometheus-stack Helm chart with helm_release but WITHOUT version pinning
# Since Helm provider is crashing, RECOMMENDED: Use the community Helm provider or install manually

# ----------------------------------------------------------------------
# SIMPLIFIED: Use raw Prometheus & Grafana manifests instead of full stack
# ----------------------------------------------------------------------

# Prometheus Deployment
resource "kubectl_manifest" "prometheus_configmap" {
  yaml_body = <<-YAML
  apiVersion: v1
  kind: ConfigMap
  metadata:
    name: prometheus-config
    namespace: ${data.kubernetes_namespace.monitoring.metadata[0].name}
  data:
    prometheus.yml: |
      global:
        scrape_interval: 15s
      scrape_configs:
      - job_name: 'kubernetes-pods'
        kubernetes_sd_configs:
          - role: pod
        relabel_configs:
          - source_labels: [__meta_kubernetes_pod_annotation_prometheus_io_scrape]
            action: keep
            regex: true
          - source_labels: [__meta_kubernetes_pod_annotation_prometheus_io_path]
            action: replace
            target_label: __metrics_path__
            regex: (.+)
          - source_labels: [__address__, __meta_kubernetes_pod_annotation_prometheus_io_port]
            action: replace
            regex: ([^:]+)(?::\d+)?;(\d+)
            replacement: $$1:$$2
            target_label: __address__

      - job_name: 'kubernetes-nodes-cadvisor'
        kubernetes_sd_configs:
          - role: node
        scheme: https
        tls_config:
          ca_file: /var/run/secrets/kubernetes.io/serviceaccount/ca.crt
          insecure_skip_verify: true
        bearer_token_file: /var/run/secrets/kubernetes.io/serviceaccount/token
        relabel_configs:
          - action: labelmap
            regex: __meta_kubernetes_node_label_(.+)
          - target_label: __address__
            replacement: kubernetes.default.svc:443
          - source_labels: [__meta_kubernetes_node_name]
            regex: (.+)
            target_label: __metrics_path__
            replacement: /api/v1/nodes/$1/proxy/metrics/cadvisor

      - job_name: 'kube-state-metrics'
        kubernetes_sd_configs:
          - role: endpoints
        relabel_configs:
          - source_labels: [__meta_kubernetes_service_label_app]
            regex: kube-state-metrics
            action: keep
          - source_labels: [__meta_kubernetes_endpoint_port_name]
            regex: http-metrics
            action: keep
          - source_labels: [__meta_kubernetes_namespace]
            target_label: namespace
          - source_labels: [__meta_kubernetes_service_name]
            target_label: service  
  YAML
}

resource "kubectl_manifest" "prometheus_pvc" {
  yaml_body = <<-YAML
  apiVersion: v1
  kind: PersistentVolumeClaim
  metadata:
    name: prometheus-pvc
    namespace: ${data.kubernetes_namespace.monitoring.metadata[0].name}
  spec:
    accessModes:
      - ReadWriteOnce
    resources:
      requests:
        storage: 10Gi
    storageClassName: ${var.storage_class}
  YAML
}

resource "kubectl_manifest" "prometheus_deployment" {
  yaml_body = <<-YAML
  apiVersion: apps/v1
  kind: Deployment
  metadata:
    name: prometheus
    namespace: ${data.kubernetes_namespace.monitoring.metadata[0].name}
    labels:
      app: prometheus
  spec:
    replicas: 1
    selector:
      matchLabels:
        app: prometheus
    template:
      metadata:
        labels:
          app: prometheus
      spec:
        serviceAccountName: prometheus   # <-- add this
        initContainers:
        - name: fix-permissions
          image: busybox
          command: ["sh", "-c", "chown -R 65534:65534 /prometheus"]
          volumeMounts:
          - name: data
            mountPath: /prometheus
          securityContext:
            runAsUser: 0   # run as root to change ownership
        containers:
        - name: prometheus
          image: prom/prometheus:v2.45.0
          args:
            - "--config.file=/etc/prometheus/prometheus.yml"
            - "--storage.tsdb.path=/prometheus"
            - "--storage.tsdb.retention.time=15d"
          ports:
          - containerPort: 9090
            name: http
          volumeMounts:
          - name: config
            mountPath: /etc/prometheus
          - name: data
            mountPath: /prometheus
          resources:
            requests:
              memory: 512Mi
              cpu: 250m
            limits:
              memory: 1Gi
              cpu: 500m
        volumes:
        - name: config
          configMap:
            name: prometheus-config
        - name: data
          persistentVolumeClaim:
            claimName: prometheus-pvc
  YAML

  depends_on = [
    kubectl_manifest.prometheus_configmap,
    kubectl_manifest.prometheus_pvc,
    kubectl_manifest.prometheus_serviceaccount,
    kubectl_manifest.prometheus_clusterrolebinding
  ]
}

resource "kubectl_manifest" "prometheus_service" {
  yaml_body = <<-YAML
  apiVersion: v1
  kind: Service
  metadata:
    name: prometheus
    namespace: ${data.kubernetes_namespace.monitoring.metadata[0].name}
    labels:
      app: prometheus
  spec:
    type: ClusterIP
    ports:
    - port: 9090
      targetPort: http
      name: http
    selector:
      app: prometheus
  YAML

  depends_on = [kubectl_manifest.prometheus_deployment]
}

# ServiceAccount for Prometheus
resource "kubectl_manifest" "prometheus_serviceaccount" {
  yaml_body = <<-YAML
  apiVersion: v1
  kind: ServiceAccount
  metadata:
    name: prometheus
    namespace: ${data.kubernetes_namespace.monitoring.metadata[0].name}
  YAML
}

# ClusterRole for Prometheus
resource "kubectl_manifest" "prometheus_clusterrole" {
  yaml_body = <<-YAML
  apiVersion: rbac.authorization.k8s.io/v1
  kind: ClusterRole
  metadata:
    name: prometheus
  rules:
  - apiGroups: [""]
    resources: ["nodes", "nodes/proxy", "services", "endpoints", "pods"]
    verbs: ["get", "list", "watch"]
  - apiGroups: ["extensions", "networking.k8s.io"]
    resources: ["ingresses"]
    verbs: ["get", "list", "watch"]
  - nonResourceURLs: ["/metrics"]
    verbs: ["get"]
  YAML
}

# ClusterRoleBinding for Prometheus
resource "kubectl_manifest" "prometheus_clusterrolebinding" {
  yaml_body = <<-YAML
  apiVersion: rbac.authorization.k8s.io/v1
  kind: ClusterRoleBinding
  metadata:
    name: prometheus
  roleRef:
    apiGroup: rbac.authorization.k8s.io
    kind: ClusterRole
    name: prometheus
  subjects:
  - kind: ServiceAccount
    name: prometheus
    namespace: ${data.kubernetes_namespace.monitoring.metadata[0].name}
  YAML
  depends_on = [
    kubectl_manifest.prometheus_serviceaccount,
    kubectl_manifest.prometheus_clusterrole
  ]
}

# ----------------------------------------------------------------------
# GRAFANA - Using kubectl_manifest
# ----------------------------------------------------------------------

resource "kubectl_manifest" "grafana_pvc" {
  yaml_body = <<-YAML
  apiVersion: v1
  kind: PersistentVolumeClaim
  metadata:
    name: grafana-pvc
    namespace: ${data.kubernetes_namespace.monitoring.metadata[0].name}
  spec:
    accessModes:
      - ReadWriteOnce
    resources:
      requests:
        storage: 5Gi
    storageClassName: ${var.storage_class}
  YAML
}

resource "kubectl_manifest" "grafana_datasources" {
  yaml_body = <<-YAML
  apiVersion: v1
  kind: ConfigMap
  metadata:
    name: grafana-datasources
    namespace: ${data.kubernetes_namespace.monitoring.metadata[0].name}
  data:
    datasources.yaml: |
      apiVersion: 1
      datasources:
      - name: Prometheus
        type: prometheus
        url: http://prometheus.${data.kubernetes_namespace.monitoring.metadata[0].name}.svc.cluster.local:9090
        access: proxy
        isDefault: true
  YAML
}

# monitoring.tf - COMPLETE WORKING GRAFANA DEPLOYMENT

resource "kubernetes_deployment" "grafana" {
  metadata {
    name      = "grafana"
    namespace = data.kubernetes_namespace.monitoring.metadata[0].name
    labels = {
      app = "grafana"
    }
  }

  spec {
    replicas = 1

    selector {
      match_labels = {
        app = "grafana"
      }
    }

    template {
      metadata {
        labels = {
          app = "grafana"
        }
      }

      spec {
        # ✅ CRITICAL: Run as root temporarily to fix permissions
        init_container {
          name    = "fix-permissions"
          image   = "busybox:latest"
          command = ["sh", "-c", "chown -R 472:472 /var/lib/grafana && chmod -R 755 /var/lib/grafana"]
          
          security_context {
            run_as_user = 0  # Run as root
          }
          
          volume_mount {
            name       = "grafana-storage"
            mount_path = "/var/lib/grafana"
          }
        }

        # ✅ CRITICAL: Run as grafana user (UID 472)
        security_context {
          run_as_user = 472
          run_as_group = 472
          fs_group    = 472
        }

        container {
          name  = "grafana"
          image = "grafana/grafana:10.2.0"
          
          port {
            container_port = 3000
            name           = "grafana"
          }

          # ✅ Essential environment variables
          env {
            name  = "GF_SECURITY_ADMIN_USER"
            value = "admin"
          }

          env {
            name  = "GF_SECURITY_ADMIN_PASSWORD"
            value = var.grafana_password
          }

          # ✅ Disable plugins to avoid download issues
          env {
            name  = "GF_INSTALL_PLUGINS"
            value = ""
          }

          # ✅ Set proper paths
          env {
            name  = "GF_PATHS_DATA"
            value = "/var/lib/grafana"
          }

          env {
            name  = "GF_PATHS_LOGS"
            value = "/var/log/grafana"
          }

          # ✅ Volume mounts
          volume_mount {
            name       = "grafana-storage"
            mount_path = "/var/lib/grafana"
          }

          # ✅ Resources
          resources {
            requests = {
              memory = "256Mi"
              cpu    = "100m"
            }
            limits = {
              memory = "512Mi"
              cpu    = "200m"
            }
          }

          # ✅ Health checks
          liveness_probe {
            http_get {
              path = "/api/health"
              port = 3000
            }
            initial_delay_seconds = 30
            period_seconds        = 10
            timeout_seconds       = 5
            failure_threshold     = 3
          }

          readiness_probe {
            http_get {
              path = "/api/health"
              port = 3000
            }
            initial_delay_seconds = 30
            period_seconds        = 10
            timeout_seconds       = 5
            failure_threshold     = 3
          }
        }

        # ✅ Volumes
        volume {
          name = "grafana-storage"
          persistent_volume_claim {
            claim_name = "grafana-pvc"
          }
        }

      
      }
    }
  }
}

resource "kubernetes_service" "grafana" {
  metadata {
    name      = "grafana"
    namespace = data.kubernetes_namespace.monitoring.metadata[0].name
    labels = {
      app = "grafana"
    }
  }

  spec {
    selector = {
      app = "grafana"
    }

    port {
      name        = "http"
      port        = 80
      target_port = 3000
    }

    type = "ClusterIP"
  }

  depends_on = [kubernetes_deployment.grafana]
}

resource "kubernetes_ingress_v1" "grafana" {
  metadata {
    name = "grafana-ingress"
    namespace = data.kubernetes_namespace.monitoring.metadata[0].name
    annotations = {
      "kubernetes.io/ingress.class" = "nginx"
      "nginx.ingress.kubernetes.io/proxy-body-size" = "50m"
      "nginx.ingress.kubernetes.io/proxy-read-timeout" = "3600"
      "nginx.ingress.kubernetes.io/proxy-send-timeout" = "3600"
    }
  }
  spec {
    ingress_class_name = "nginx"
    rule {
      host = "grafana.local"
      http {
        path {
          path = "/"
          path_type = "Prefix"
          backend {
            service {
              name = kubernetes_service.grafana.metadata[0].name
              port {
                number = 80  # Service port
              }
            }
          }
        }
      }
    }
  }
  depends_on = [
    kubernetes_service.grafana,
    kubectl_manifest.ingress_nginx_service
  ]
}

# Kube-State-Metrics Deployment
resource "kubectl_manifest" "kube_state_metrics_deployment" {
  yaml_body = <<-YAML
  apiVersion: apps/v1
  kind: Deployment
  metadata:
    name: kube-state-metrics
    namespace: ${data.kubernetes_namespace.monitoring.metadata[0].name}
    labels:
      app: kube-state-metrics
  spec:
    replicas: 1
    selector:
      matchLabels:
        app: kube-state-metrics
    template:
      metadata:
        labels:
          app: kube-state-metrics
      spec:
        serviceAccountName: kube-state-metrics  # We'll add RBAC below
        containers:
        - name: kube-state-metrics
          image: registry.k8s.io/kube-state-metrics/kube-state-metrics:v2.12.0  # Latest stable as of 2026
          ports:
          - containerPort: 8080
            name: http-metrics
          resources:
            requests:
              cpu: "100m"
              memory: "250Mi"
            limits:
              cpu: "500m"
              memory: "500Mi"
          readinessProbe:
            httpGet:
              path: /healthz
              port: 8080
            initialDelaySeconds: 5
            periodSeconds: 5
          livenessProbe:
            httpGet:
              path: /healthz
              port: 8080
            initialDelaySeconds: 5
            periodSeconds: 5
  YAML
}

# Kube-State-Metrics Service
resource "kubectl_manifest" "kube_state_metrics_service" {
  yaml_body = <<-YAML
  apiVersion: v1
  kind: Service
  metadata:
    name: kube-state-metrics
    namespace: ${data.kubernetes_namespace.monitoring.metadata[0].name}
    labels:
      app: kube-state-metrics
  spec:
    type: ClusterIP
    ports:
    - port: 8080
      targetPort: 8080
      protocol: TCP
      name: http-metrics
    selector:
      app: kube-state-metrics
  YAML
  depends_on = [kubectl_manifest.kube_state_metrics_deployment]
}

# ServiceAccount for Kube-State-Metrics
resource "kubectl_manifest" "kube_state_metrics_serviceaccount" {
  yaml_body = <<-YAML
  apiVersion: v1
  kind: ServiceAccount
  metadata:
    name: kube-state-metrics
    namespace: ${data.kubernetes_namespace.monitoring.metadata[0].name}
  YAML
}

# ClusterRole for Kube-State-Metrics (read access to k8s objects)
resource "kubectl_manifest" "kube_state_metrics_clusterrole" {
  yaml_body = <<-YAML
  apiVersion: rbac.authorization.k8s.io/v1
  kind: ClusterRole
  metadata:
    name: kube-state-metrics
  rules:
  - apiGroups: [""]
    resources: ["configmaps", "secrets", "nodes", "pods", "services", "resourcequotas", "replicationcontrollers", "limitranges", "persistentvolumeclaims", "namespaces"]
    verbs: ["list", "watch"]
  - apiGroups: ["apps"]
    resources: ["statefulsets", "daemonsets", "deployments", "replicasets"]
    verbs: ["list", "watch"]
  - apiGroups: ["batch"]
    resources: ["cronjobs", "jobs"]
    verbs: ["list", "watch"]
  - apiGroups: ["autoscaling"]
    resources: ["horizontalpodautoscalers"]
    verbs: ["list", "watch"]
  - apiGroups: ["policy"]
    resources: ["poddisruptionbudgets"]
    verbs: ["list", "watch"]
  - apiGroups: ["certificates.k8s.io"]
    resources: ["certificatesigningrequests"]
    verbs: ["list", "watch"]
  - apiGroups: ["storage.k8s.io"]
    resources: ["storageclasses", "volumeattachments"]
    verbs: ["list", "watch"]
  - apiGroups: ["admissionregistration.k8s.io"]
    resources: ["mutatingwebhookconfigurations", "validatingwebhookconfigurations"]
    verbs: ["list", "watch"]
  - apiGroups: ["networking.k8s.io"]
    resources: ["networkpolicies", "ingresses"]
    verbs: ["list", "watch"]
  - apiGroups: ["coordination.k8s.io"]
    resources: ["leases"]
    verbs: ["list", "watch"]
  YAML
}

# ClusterRoleBinding
resource "kubectl_manifest" "kube_state_metrics_clusterrolebinding" {
  yaml_body = <<-YAML
  apiVersion: rbac.authorization.k8s.io/v1
  kind: ClusterRoleBinding
  metadata:
    name: kube-state-metrics
  roleRef:
    apiGroup: rbac.authorization.k8s.io
    kind: ClusterRole
    name: kube-state-metrics
  subjects:
  - kind: ServiceAccount
    name: kube-state-metrics
    namespace: ${data.kubernetes_namespace.monitoring.metadata[0].name}
  YAML
  depends_on = [
    kubectl_manifest.kube_state_metrics_serviceaccount,
    kubectl_manifest.kube_state_metrics_clusterrole
  ]
}