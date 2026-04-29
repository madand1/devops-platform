# ─────────────────────────────────────────────────────────────────────────────
# outputs.tf - Información útil tras el terraform apply
# ─────────────────────────────────────────────────────────────────────────────

output "cluster_name" {
  description = "Nombre del cluster"
  value       = kind_cluster.main.name
}

output "cluster_endpoint" {
  description = "API endpoint del cluster"
  value       = kind_cluster.main.endpoint
}

output "kubeconfig_path" {
  description = "Ruta al kubeconfig generado"
  value       = "~/.kube/config  (cluster: ${kind_cluster.main.name})"
}

output "app_namespace" {
  description = "Namespace de la aplicación"
  value       = kubernetes_namespace.app.metadata[0].name
}

output "worker_nodes" {
  description = "Número de workers provisionados"
  value       = var.worker_nodes
}

output "ingress_enabled" {
  description = "NGINX Ingress instalado"
  value       = var.enable_ingress
}

output "next_steps" {
  description = "Pasos siguientes"
  value = <<-EOT
    ✅ Cluster listo. Pasos siguientes:
    
    1. Configurar nodos con Ansible:
       cd ../ansible && ansible-playbook playbooks/site.yml
    
    2. Desplegar la aplicación:
       kubectl apply -f ../k8s/
    
    3. O usar el Makefile (desde raíz):
       make deploy
  EOT
}
