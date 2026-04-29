# ─────────────────────────────────────────────────────────────────────────────
# main.tf - Provisiona el cluster Kind + Helm charts base
# Author: Andrés Morales González (@madand1)
# ─────────────────────────────────────────────────────────────────────────────

# ── 1. Cluster Kind (Kubernetes local con Docker) ─────────────────────────────
resource "kind_cluster" "main" {
  name            = var.cluster_name
  wait_for_ready  = true

  kind_config {
    kind        = "Cluster"
    api_version = "kind.x-k8s.io/v1alpha4"

    # Nodo control-plane con puerto HTTP/HTTPS para Ingress
    node {
      role  = "control-plane"
      image = "kindest/node:${var.k8s_version}"

      kubeadm_config_patches = [
        <<-YAML
          kind: InitConfiguration
          nodeRegistration:
            kubeletExtraArgs:
              node-labels: "ingress-ready=true"
        YAML
      ]

      extra_port_mappings {
        container_port = 80
        host_port      = 8080
        protocol       = "TCP"
      }
      extra_port_mappings {
        container_port = 443
        host_port      = 8443
        protocol       = "TCP"
      }
    }

    # Nodos worker dinámicos según variable
    dynamic "node" {
      for_each = range(var.worker_nodes)
      content {
        role  = "worker"
        image = "kindest/node:${var.k8s_version}"
      }
    }
  }
}

# ── 2. Proveedores dependientes del cluster ───────────────────────────────────
provider "kubernetes" {
  host                   = kind_cluster.main.endpoint
  client_certificate     = kind_cluster.main.client_certificate
  client_key             = kind_cluster.main.client_key
  cluster_ca_certificate = kind_cluster.main.cluster_ca_certificate
}

provider "helm" {
  kubernetes {
    host                   = kind_cluster.main.endpoint
    client_certificate     = kind_cluster.main.client_certificate
    client_key             = kind_cluster.main.client_key
    cluster_ca_certificate = kind_cluster.main.cluster_ca_certificate
  }
}

# ── 3. Namespace de la aplicación ─────────────────────────────────────────────
resource "kubernetes_namespace" "app" {
  metadata {
    name   = var.app_namespace
    labels = var.tags
  }
  depends_on = [kind_cluster.main]
}

# ── 4. NGINX Ingress Controller (condicional) ─────────────────────────────────
resource "helm_release" "ingress_nginx" {
  count      = var.enable_ingress ? 1 : 0
  name       = "ingress-nginx"
  repository = "https://kubernetes.github.io/ingress-nginx"
  chart      = "ingress-nginx"
  version    = "4.10.1"
  namespace  = "ingress-nginx"
  create_namespace = true

  set {
    name  = "controller.service.type"
    value = "NodePort"
  }
  set {
    name  = "controller.hostPort.enabled"
    value = "true"
  }
  set {
    name  = "controller.nodeSelector.ingress-ready"
    value = "true"
  }

  depends_on = [kubernetes_namespace.app]
}

# ── 5. Metrics Server ─────────────────────────────────────────────────────────
resource "helm_release" "metrics_server" {
  count      = var.enable_metrics_server ? 1 : 0
  name       = "metrics-server"
  repository = "https://kubernetes-sigs.github.io/metrics-server/"
  chart      = "metrics-server"
  version    = "3.12.1"
  namespace  = "kube-system"

  set {
    name  = "args[0]"
    value = "--kubelet-insecure-tls"   # necesario en Kind (sin certs válidos)
  }

  depends_on = [kubernetes_namespace.app]
}

# ── 6. Generar inventario Ansible dinámicamente ───────────────────────────────
resource "local_file" "ansible_inventory" {
  filename = "${path.module}/../ansible/inventory/hosts.yml"
  content  = templatefile("${path.module}/templates/inventory.yml.tpl", {
    cluster_name    = var.cluster_name
    worker_nodes    = var.worker_nodes
    kubeconfig_path = pathexpand("~/.kube/config")
  })
}
