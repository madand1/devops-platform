# ⚙️ DevOps Platform

> Infraestructura completa automatizada con Terraform + Ansible + Kubernetes.
> Un solo comando despliega el cluster, configura los nodos y lanza la aplicación.

**Author:** Andrés Morales González | DevOps Engineer  
**Docker Hub:** [madand1/devops-platform](https://hub.docker.com/r/madand1/devops-platform)

---

## ¿Qué hace?

```
make all
```

Y eso es todo. Ese único comando:

1. **Terraform** provisiona un cluster Kubernetes local (Kind) con 1 control-plane + 2 workers, instala NGINX Ingress y Metrics Server vía Helm, y genera el inventario Ansible automáticamente.
2. **Ansible** configura el entorno: instala paquetes base, aplica hardening SSH, configura UFW + fail2ban, instala Docker CE con buenas prácticas de producción.
3. **Kubernetes** despliega un Infrastructure Dashboard que muestra en tiempo real el estado de nodos, pods y deployments del cluster.

---

## Arquitectura

```
make all
  │
  ├─ [Terraform] ──▶ Kind Cluster (1 control-plane + 2 workers)
  │                   ├─ Helm: NGINX Ingress Controller
  │                   ├─ Helm: Metrics Server (HPA)
  │                   └─ local_file: genera inventory Ansible
  │
  ├─ [Ansible] ────▶ Configuración de nodos
  │                   ├─ role/common:   paquetes, sysctl, usuario devops
  │                   ├─ role/security: SSH hardening, UFW, fail2ban
  │                   └─ role/docker:   Docker CE + daemon.json hardened
  │
  └─ [Kubernetes] ─▶ Infrastructure Dashboard
                      ├─ Deployment (2 réplicas, rolling update)
                      ├─ HPA (2–5 pods, CPU 70%)
                      ├─ RBAC (ClusterRole read-only)
                      ├─ Ingress (dashboard.local)
                      └─ Prometheus /metrics
```

---

## Estructura

```
devops-platform/
├── terraform/
│   ├── providers.tf        # Kind + K8s + Helm providers
│   ├── variables.tf        # worker_nodes, cluster_name, etc.
│   ├── main.tf             # Cluster + Helm releases + inventory gen
│   ├── outputs.tf          # Endpoint, kubeconfig, next steps
│   └── templates/
│       └── inventory.yml.tpl   # Inventario Ansible dinámico
│
├── ansible/
│   ├── ansible.cfg
│   ├── inventory/hosts.yml     # Generado por Terraform
│   └── playbooks/
│       └── site.yml            # Playbook maestro
│   └── roles/
│       ├── common/             # Paquetes, sysctl, usuario, aliases
│       ├── security/           # SSH hardening, UFW, fail2ban
│       └── docker/             # Docker CE + daemon.json
│
├── k8s/
│   └── platform.yaml           # Namespace, RBAC, Deployment, HPA, Ingress
│
├── app/
│   ├── main.py                 # Dashboard Flask (lee K8s API)
│   ├── requirements.txt
│   └── Dockerfile              # Multi-stage, non-root
│
├── Makefile                    # Orquestador principal
└── .github/workflows/ci-cd.yml
```

---

## Requisitos

```bash
# Instalar herramientas
brew install terraform kind kubectl ansible docker
# o en Linux:
# apt install docker.io ansible && snap install terraform kubectl
```

---

## Uso

```bash
git clone https://github.com/madand1/devops-platform
cd devops-platform

# Ver herramientas disponibles
make verify

# Despliegue completo (Terraform + Ansible + K8s)
make all

# Solo crear el cluster
make cluster

# Solo configurar con Ansible
make ansible

# Solo desplegar la app en K8s
make k8s-deploy

# Ver estado del cluster
make status

# Abrir el dashboard
make dashboard    # → http://localhost:8080

# Destruir todo
make destroy
```

---

## Variables Terraform

```hcl
# terraform/terraform.tfvars (crear este archivo)
cluster_name          = "mi-cluster"
worker_nodes          = 3          # 1-5
enable_ingress        = true
enable_metrics_server = true
```

---

## Ansible - Roles

| Role | Qué hace |
|---|---|
| `common` | apt update, paquetes base, timezone Madrid, sysctl K8s, usuario devops, aliases |
| `security` | SSH hardening (no root, no password), UFW firewall, fail2ban (3 intentos → ban 2h) |
| `docker` | Docker CE, daemon.json (log rotation, overlay2, cgroupdriver=systemd, metrics) |

Ejecutar un rol concreto:
```bash
make ansible-security
make ansible-docker
```

---

## CI/CD

```
git push → flake8 + terraform validate → build Docker → push madand1/devops-platform → Trivy scan
```

Secrets necesarios en GitHub:
- `DOCKERHUB_USERNAME` → madand1
- `DOCKERHUB_TOKEN` → token de Docker Hub

---

*Built with Terraform · Ansible · Kubernetes · Docker · Python*  
*by Andrés Morales González — github.com/madand1*
