# outputs.tf - AMENDED VERSION
data "kubernetes_service" "ingress_nginx" {
  metadata {
    name      = "ingress-nginx-controller"
    namespace = "ingress-nginx"
  }
  
  depends_on = [helm_release.ingress_nginx]
}

output "load_balancer_ip" {
  description = "LoadBalancer IP assigned by MetalLB"
  value       = try(data.kubernetes_service.ingress_nginx.status[0].load_balancer[0].ingress[0].ip, "pending")
  depends_on  = [data.kubernetes_service.ingress_nginx]  # ADD THIS
}

output "jenkins_url" {
  description = "Jenkins web interface URL"
  value       = "http://${try(data.kubernetes_service.ingress_nginx.status[0].load_balancer[0].ingress[0].ip, "pending")}/jenkins"
  depends_on  = [data.kubernetes_service.ingress_nginx]  # ADD THIS
}

output "grafana_url" {
  description = "Grafana web interface URL"
  value       = "http://${try(data.kubernetes_service.ingress_nginx.status[0].load_balancer[0].ingress[0].ip, "pending")}/grafana"
  depends_on  = [data.kubernetes_service.ingress_nginx]  # ADD THIS
}

output "app_urls" {
  description = "All application URLs"
  value = {
    cart        = "http://${try(data.kubernetes_service.ingress_nginx.status[0].load_balancer[0].ingress[0].ip, "pending")}/cart"
    products    = "http://${try(data.kubernetes_service.ingress_nginx.status[0].load_balancer[0].ingress[0].ip, "pending")}/products"
    jenkins     = "http://${try(data.kubernetes_service.ingress_nginx.status[0].load_balancer[0].ingress[0].ip, "pending")}/jenkins"
    grafana     = "http://${try(data.kubernetes_service.ingress_nginx.status[0].load_balancer[0].ingress[0].ip, "pending")}/grafana"
    prometheus  = "http://${try(data.kubernetes_service.ingress_nginx.status[0].load_balancer[0].ingress[0].ip, "pending")}/prometheus"
    alertmanager = "http://${try(data.kubernetes_service.ingress_nginx.status[0].load_balancer[0].ingress[0].ip, "pending")}/alertmanager"
  }
  depends_on = [data.kubernetes_service.ingress_nginx]  # ADD THIS
}

output "postgres_connection" {
  description = "PostgreSQL connection string"
  value       = "postgresql://admin:${var.postgres_password}@postgres.database.svc.cluster.local:5432/micromart"
  sensitive   = true
  # No depends_on needed - this is internal DNS
}

output "ingress_service_info" {
  description = "NGINX Ingress LoadBalancer service information"
  value = {
    name        = data.kubernetes_service.ingress_nginx.metadata[0].name
    namespace   = data.kubernetes_service.ingress_nginx.metadata[0].namespace
    external_ip = try(data.kubernetes_service.ingress_nginx.status[0].load_balancer[0].ingress[0].ip, null)
    ports       = data.kubernetes_service.ingress_nginx.spec[0].port
  }
  sensitive = false
  depends_on = [data.kubernetes_service.ingress_nginx]  # ADD THIS
}