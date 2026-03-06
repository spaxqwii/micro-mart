# hosts.tf - Auto-update /etc/hosts

resource "null_resource" "update_hosts" {
  triggers = {
    ip = try(data.kubernetes_service.ingress_nginx.status[0].load_balancer[0].ingress[0].ip, "")
  }
  
  provisioner "local-exec" {
    command = <<-EOT
      # Clean old entries
      sudo sed -i '/micro-mart.local/d' /etc/hosts
      sudo sed -i '/jenkins.local/d' /etc/hosts
      sudo sed -i '/grafana.local/d' /etc/hosts
      sudo sed -i '/prometheus.local/d' /etc/hosts
      
      # Add new entry
      if [ -n "${try(data.kubernetes_service.ingress_nginx.status[0].load_balancer[0].ingress[0].ip, "")}" ]; then
        echo "${try(data.kubernetes_service.ingress_nginx.status[0].load_balancer[0].ingress[0].ip, "")} micro-mart.local jenkins.local grafana.local prometheus.local" | sudo tee -a /etc/hosts
      fi
    EOT
  }
  
  depends_on = [data.kubernetes_service.ingress_nginx]
}