# Data sources for EXISTING namespaces
data "kubernetes_namespace" "argocd" {
  metadata {
    name = "argocd"
  }
}
data "kubernetes_namespace" "micro_mart" {
  metadata {
    name = "micro-mart"
  }
}

data "kubernetes_namespace" "monitoring" {
  metadata {
    name = "monitoring"
  }
}

data "kubernetes_namespace" "jenkins" {
  metadata {
    name = "jenkins"
  }
}

data "kubernetes_namespace" "postgres" {  # Changed from "database" to "postgres"
  metadata {
    name = "postgres"
  }
}
data "kubernetes_namespace" "ingress_nginx" {
  metadata {
    name = "ingress-nginx"
    
    # Add Helm-style labels to avoid ownership conflicts with existing installation
    labels = {
      "app.kubernetes.io/managed-by" = "Terraform"
      "app.kubernetes.io/instance"   = "ingress-nginx"
      "app.kubernetes.io/name"       = "ingress-nginx"
    }
  }
}