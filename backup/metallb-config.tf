# metallb-config.tf (ONLY add these - skip the helm_release!)

# IP Address Pool for LoadBalancer services
resource "kubectl_manifest" "ip_address_pool" {
  yaml_body = <<-YAML
  apiVersion: metallb.io/v1beta1
  kind: IPAddressPool
  metadata:
    name: production-pool
    namespace: metallb-system
  spec:
    addresses:
    - 192.168.49.100-192.168.49.110
    autoAssign: true
  YAML
}

# L2 Advertisement
resource "kubectl_manifest" "l2_advertisement" {
  yaml_body = <<-YAML
  apiVersion: metallb.io/v1beta1
  kind: L2Advertisement
  metadata:
    name: production-l2-ad
    namespace: metallb-system
  spec:
    ipAddressPools:
    - production-pool
  YAML
  
  depends_on = [kubectl_manifest.ip_address_pool]
}