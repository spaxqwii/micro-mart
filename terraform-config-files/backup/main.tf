# providers.tf
provider "kubernetes" {
  config_path = "~/.kube/config"
}

# Data sources for EXISTING namespaces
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