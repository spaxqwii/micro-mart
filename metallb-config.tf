# metallb-config.tf (ONLY add these - skip the helm_release!)

# Install MetalLB manifest (CRDs + components)
resource "null_resource" "install_metallb" {
  provisioner "local-exec" {
    command = "kubectl apply -f https://raw.githubusercontent.com/metallb/metallb/v0.14.5/config/manifests/metallb-native.yaml"
  }
  triggers = {
    version = "v0.14.5"  # Change to re-install if needed (check latest at metallb.universe.tf)
  }
}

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

  depends_on = [null_resource.install_metallb]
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

  depends_on = [
    null_resource.install_metallb,
    kubectl_manifest.ip_address_pool
  ]
}