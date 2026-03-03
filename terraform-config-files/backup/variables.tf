# variables.tf
variable "minikube_ip" {
  description = "Minikube IP address"
  type        = string
  default     = "192.168.49.2"
}

variable "jenkins_password" {
  description = "Jenkins admin password"
  type        = string
  default     = "admin"
  sensitive   = true
}

variable "postgres_password" {
  description = "PostgreSQL password"
  type        = string
  default     = "admin123"
  sensitive   = true
}

variable "enable_jenkins_persistence" {
  description = "Enable persistent storage for Jenkins"
  type        = bool
  default     = true
}

variable "grafana_password" {
  description = "Grafana admin password"
  type        = string
  default     = "admin"
  sensitive   = true
}

variable "redis_password" {
  description = "redis admin password"
  type        = string
  default     = "redispass123"
  sensitive   = true
}

variable "storage_class" {
  description = "Storage class name"
  type        = string
  default     = "standard"
}

variable "create_namespaces" {
  description = "Whether to create namespaces or use existing ones"
  type        = bool
  default     = false
}