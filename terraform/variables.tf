# ─────────────────────────────────────────────────────────────────────────────
# variables.tf - Parámetros configurables del cluster
# ─────────────────────────────────────────────────────────────────────────────

variable "cluster_name" {
  description = "Nombre del cluster Kind"
  type        = string
  default     = "devops-platform"
}

variable "k8s_version" {
  description = "Versión de Kubernetes (imagen Kind)"
  type        = string
  default     = "v1.30.0"
}

variable "worker_nodes" {
  description = "Número de nodos worker"
  type        = number
  default     = 2

  validation {
    condition     = var.worker_nodes >= 1 && var.worker_nodes <= 5
    error_message = "worker_nodes debe estar entre 1 y 5."
  }
}

variable "app_namespace" {
  description = "Namespace de Kubernetes para la aplicación"
  type        = string
  default     = "devops-platform"
}

variable "app_replicas" {
  description = "Réplicas iniciales de la aplicación"
  type        = number
  default     = 2
}

variable "enable_ingress" {
  description = "Instalar NGINX Ingress Controller vía Helm"
  type        = bool
  default     = true
}

variable "enable_metrics_server" {
  description = "Instalar Metrics Server (necesario para HPA)"
  type        = bool
  default     = true
}

variable "tags" {
  description = "Tags/labels comunes para los recursos"
  type        = map(string)
  default = {
    project     = "devops-platform"
    environment = "local"
    managed_by  = "terraform"
    author      = "andres-morales"
  }
}
