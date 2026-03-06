# Define the Argo CD Application for micro-mart
# Installs Argo CD CRDs + core components (small & reliable)
resource "null_resource" "argocd_core_install" {
  provisioner "local-exec" {
    command = <<-EOT
      kubectl create namespace argocd --dry-run=client -o yaml | kubectl apply -f -
      kubectl apply -n argocd \
        -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/core-install.yaml \
        --server-side --force-conflicts
    EOT
  }
  triggers = {
    version = "stable"  # Change to force re-run if needed
  }
}

resource "kubectl_manifest" "micro_mart" {
  yaml_body = <<YAML
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: micro-mart
  namespace: argocd
  finalizers:
    - resources-finalizer.argocd.argoproj.io
spec:
  project: default
  source:
    repoURL: https://github.com/spaxqwii/micro-mart.git
    targetRevision: master
    path: applications/micro-mart/overlays/production
    kustomize:
      namePrefix: prod-                     # optional – adjust to your overlay
  destination:
    server: https://kubernetes.default.svc
    namespace: micro-mart
  syncPolicy:
    automated:
      prune: true
      selfHeal: true
      allowEmpty: false
    syncOptions:
      - CreateNamespace=true                 # ensures namespace exists
      - PruneLast=true
      - ApplyOutOfSyncOnly=true
    retry:
      limit: 5
      backoff:
        duration: 5s
        factor: 2
        maxDuration: 3m
  # Optional: ignore differences for fields like replicas if you want to allow manual scaling
  ignoreDifferences:
    - group: apps
      kind: Deployment
      jsonPointers:
        - /spec/replicas
YAML

  # Ensure the namespace exists before Argo CD tries to create resources
  depends_on = [
    data.kubernetes_namespace.micro_mart,
    data.kubernetes_namespace.argocd,          # Argo CD namespace (if you have this data source)
    null_resource.argocd_core_install,         # ← THIS IS THE IMPORTANT ONE
    # OR if you used a kubectl_manifest for the full install:
    # kubectl_manifest.argocd_install
  ]
}