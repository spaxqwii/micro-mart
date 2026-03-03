# postgres with kubectl
resource "kubectl_manifest" "postgres_namespace" {
  yaml_body = <<-YAML
  apiVersion: v1
  kind: Namespace
  metadata:
    name: postgres
  YAML
}

resource "kubectl_manifest" "postgres_pvc" {
  yaml_body = <<-YAML
  apiVersion: v1
  kind: PersistentVolumeClaim
  metadata:
    name: postgres-pvc
    namespace: postgres
  spec:
    accessModes:
      - ReadWriteOnce
    resources:
      requests:
        storage: 2Gi
    storageClassName: ${var.storage_class}
  YAML
}

resource "kubectl_manifest" "postgres_deployment" {
  yaml_body = <<-YAML
  apiVersion: apps/v1
  kind: Deployment
  metadata:
    name: postgres
    namespace: postgres
    labels:
      app: postgres
  spec:
    replicas: 1
    selector:
      matchLabels:
        app: postgres
    template:
      metadata:
        labels:
          app: postgres
      spec:
        containers:
        - name: postgres
          image: postgres:15-alpine
          ports:
          - containerPort: 5432
          env:
          - name: POSTGRES_DB
            value: micromart
          - name: POSTGRES_USER
            value: admin
          - name: POSTGRES_PASSWORD
            value: ${var.postgres_password}
          volumeMounts:
          - name: data
            mountPath: /var/lib/postgresql/data
          resources:
            requests:
              memory: 256Mi
              cpu: 250m
            limits:
              memory: 512Mi
              cpu: 500m
        volumes:
        - name: data
          persistentVolumeClaim:
            claimName: postgres-pvc
  YAML
  
  depends_on = [kubectl_manifest.postgres_pvc]
}

resource "kubectl_manifest" "postgres_service" {
  yaml_body = <<-YAML
  apiVersion: v1
  kind: Service
  metadata:
    name: postgres
    namespace: postgres
  spec:
    selector:
      app: postgres
    ports:
    - port: 5432
      targetPort: 5432
    type: ClusterIP
  YAML
}

# Redis with kubectl
resource "kubectl_manifest" "redis_pvc" {
  yaml_body = <<-YAML
  apiVersion: v1
  kind: PersistentVolumeClaim
  metadata:
    name: redis-pvc
    namespace: postgres
  spec:
    accessModes:
      - ReadWriteOnce
    resources:
      requests:
        storage: 1Gi
    storageClassName: ${var.storage_class}
  YAML
}

resource "kubectl_manifest" "redis_deployment" {
  yaml_body = <<-YAML
  apiVersion: apps/v1
  kind: Deployment
  metadata:
    name: redis
    namespace: postgres
    labels:
      app: redis
  spec:
    replicas: 1
    selector:
      matchLabels:
        app: redis
    template:
      metadata:
        labels:
          app: redis
      spec:
        containers:
        - name: redis
          image: redis:7-alpine
          ports:
          - containerPort: 6379
          args: ["--requirepass", "${var.redis_password}"]
          volumeMounts:
          - name: data
            mountPath: /data
          resources:
            requests:
              memory: 256Mi
              cpu: 250m
            limits:
              memory: 512Mi
              cpu: 500m
        volumes:
        - name: data
          persistentVolumeClaim:
            claimName: redis-pvc
  YAML
  
  depends_on = [kubectl_manifest.redis_pvc]
}

resource "kubectl_manifest" "redis_service" {
  yaml_body = <<-YAML
  apiVersion: v1
  kind: Service
  metadata:
    name: redis
    namespace: postgres
  spec:
    selector:
      app: redis
    ports:
    - port: 6379
      targetPort: 6379
    type: ClusterIP
  YAML
}