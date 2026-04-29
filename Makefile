# ─────────────────────────────────────────────────────────────────────────────
# Makefile - DevOps Platform
# Author: Andrés Morales González (@madand1)
#
# Orquesta Terraform + Ansible + Kubernetes en comandos simples.
# Uso: make help
# ─────────────────────────────────────────────────────────────────────────────

REGISTRY    := madand1
IMAGE       := devops-platform
TAG         := latest
FULL_IMAGE  := $(REGISTRY)/$(IMAGE):$(TAG)
NAMESPACE   := devops-platform
TF_DIR      := terraform
ANSIBLE_DIR := ansible

# Colores
GREEN  := \033[0;32m
BLUE   := \033[0;34m
YELLOW := \033[1;33m
RED    := \033[0;31m
NC     := \033[0m
BOLD   := \033[1m

.PHONY: help all deploy destroy build push ansible k8s-deploy k8s-delete \
        status logs clean verify fmt lint

# ── Default ───────────────────────────────────────────────────────────────────
help:
	@echo ""
	@echo "$(BOLD)━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━$(NC)"
	@echo "$(BOLD) DevOps Platform - Makefile Commands$(NC)"
	@echo "$(BOLD)━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━$(NC)"
	@echo ""
	@echo "$(BLUE)FULL LIFECYCLE$(NC)"
	@echo "  $(GREEN)make all$(NC)          → build + cluster + ansible + deploy"
	@echo "  $(RED)make destroy$(NC)      → elimina todo (cluster + imagen local)"
	@echo ""
	@echo "$(BLUE)TERRAFORM (Cluster)$(NC)"
	@echo "  $(GREEN)make cluster$(NC)      → terraform init + apply (crea el cluster Kind)"
	@echo "  $(GREEN)make tf-plan$(NC)      → terraform plan (ver qué va a crear)"
	@echo "  $(RED)make tf-destroy$(NC)   → terraform destroy"
	@echo ""
	@echo "$(BLUE)ANSIBLE (Configuración)$(NC)"
	@echo "  $(GREEN)make ansible$(NC)      → ansible-playbook site.yml (todos los roles)"
	@echo "  $(GREEN)make ansible-security$(NC) → solo rol de seguridad"
	@echo "  $(GREEN)make ansible-docker$(NC)   → solo rol de Docker"
	@echo ""
	@echo "$(BLUE)DOCKER$(NC)"
	@echo "  $(GREEN)make build$(NC)        → construir imagen Docker"
	@echo "  $(GREEN)make push$(NC)         → push a Docker Hub (madand1/devops-platform)"
	@echo ""
	@echo "$(BLUE)KUBERNETES$(NC)"
	@echo "  $(GREEN)make k8s-deploy$(NC)   → kubectl apply de todos los manifiestos"
	@echo "  $(GREEN)make k8s-delete$(NC)   → kubectl delete"
	@echo "  $(GREEN)make status$(NC)       → ver estado del cluster"
	@echo "  $(GREEN)make logs$(NC)         → logs del dashboard en tiempo real"
	@echo "  $(GREEN)make dashboard$(NC)    → port-forward al dashboard"
	@echo ""
	@echo "$(BLUE)CALIDAD$(NC)"
	@echo "  $(GREEN)make lint$(NC)         → flake8 + ansible-lint + terraform validate"
	@echo "  $(GREEN)make fmt$(NC)          → terraform fmt + autopep8"
	@echo ""

# ── Full lifecycle ─────────────────────────────────────────────────────────────
all: build cluster ansible k8s-deploy status
	@echo ""
	@echo "$(GREEN)$(BOLD)🚀 Platform desplegada completamente.$(NC)"
	@echo "  Dashboard: make dashboard"
	@echo "  Estado:    make status"

destroy: k8s-delete tf-destroy
	docker rmi $(FULL_IMAGE) 2>/dev/null || true
	@echo "$(GREEN)Platform eliminada.$(NC)"

# ── Terraform ─────────────────────────────────────────────────────────────────
cluster:
	@echo "$(BLUE)[Terraform]$(NC) Inicializando y provisionando cluster..."
	cd $(TF_DIR) && terraform init -upgrade
	cd $(TF_DIR) && terraform apply -auto-approve
	@echo "$(GREEN)Cluster listo.$(NC)"

tf-plan:
	cd $(TF_DIR) && terraform init -upgrade && terraform plan

tf-destroy:
	@echo "$(RED)[Terraform]$(NC) Destruyendo cluster..."
	cd $(TF_DIR) && terraform destroy -auto-approve

# ── Ansible ───────────────────────────────────────────────────────────────────
ansible:
	@echo "$(BLUE)[Ansible]$(NC) Ejecutando playbook completo..."
	cd $(ANSIBLE_DIR) && ansible-playbook playbooks/site.yml -v

ansible-security:
	cd $(ANSIBLE_DIR) && ansible-playbook playbooks/site.yml --tags security -v

ansible-docker:
	cd $(ANSIBLE_DIR) && ansible-playbook playbooks/site.yml --tags docker -v

ansible-check:
	cd $(ANSIBLE_DIR) && ansible-playbook playbooks/site.yml --check -v

# ── Docker ────────────────────────────────────────────────────────────────────
build:
	@echo "$(BLUE)[Docker]$(NC) Construyendo imagen $(FULL_IMAGE)..."
	docker build -t $(FULL_IMAGE) ./app
	@echo "$(GREEN)Imagen lista: $(FULL_IMAGE)$(NC)"

push: build
	@echo "$(BLUE)[Docker]$(NC) Subiendo a Docker Hub..."
	docker push $(FULL_IMAGE)
	@echo "$(GREEN)Subida completa: https://hub.docker.com/r/$(REGISTRY)/$(IMAGE)$(NC)"

# ── Kubernetes ────────────────────────────────────────────────────────────────
k8s-deploy:
	@echo "$(BLUE)[K8s]$(NC) Aplicando manifiestos..."
	kubectl apply -f k8s/
	kubectl rollout status deployment/infra-dashboard -n $(NAMESPACE) --timeout=120s
	@echo "$(GREEN)Aplicación desplegada.$(NC)"

k8s-delete:
	kubectl delete -f k8s/ --ignore-not-found=true

status:
	@echo ""
	@echo "$(BOLD)$(BLUE)[ NODES ]$(NC)"
	@kubectl get nodes -o wide 2>/dev/null || echo "  Cluster no disponible"
	@echo ""
	@echo "$(BOLD)$(BLUE)[ PODS - $(NAMESPACE) ]$(NC)"
	@kubectl get pods -n $(NAMESPACE) 2>/dev/null || true
	@echo ""
	@echo "$(BOLD)$(BLUE)[ HPA ]$(NC)"
	@kubectl get hpa -n $(NAMESPACE) 2>/dev/null || true
	@echo ""
	@echo "$(BOLD)$(BLUE)[ SERVICES ]$(NC)"
	@kubectl get svc -n $(NAMESPACE) 2>/dev/null || true

logs:
	kubectl logs -f deployment/infra-dashboard -n $(NAMESPACE)

dashboard:
	@echo "$(GREEN)Dashboard disponible en: http://localhost:8080$(NC)"
	kubectl port-forward svc/infra-dashboard-svc 8080:80 -n $(NAMESPACE)

# ── Calidad ───────────────────────────────────────────────────────────────────
lint:
	@echo "$(BLUE)[Lint]$(NC) Python..."
	flake8 app/ --max-line-length=100 || true
	@echo "$(BLUE)[Lint]$(NC) Ansible..."
	cd $(ANSIBLE_DIR) && ansible-lint playbooks/site.yml || true
	@echo "$(BLUE)[Lint]$(NC) Terraform..."
	cd $(TF_DIR) && terraform validate

fmt:
	cd $(TF_DIR) && terraform fmt -recursive
	autopep8 --in-place app/main.py 2>/dev/null || true

verify:
	@echo "$(BLUE)[Verify]$(NC) Comprobando herramientas requeridas..."
	@command -v docker     &>/dev/null && echo "  $(GREEN)✓ docker$(NC)"     || echo "  $(RED)✗ docker$(NC)"
	@command -v kubectl    &>/dev/null && echo "  $(GREEN)✓ kubectl$(NC)"    || echo "  $(RED)✗ kubectl$(NC)"
	@command -v terraform  &>/dev/null && echo "  $(GREEN)✓ terraform$(NC)"  || echo "  $(RED)✗ terraform$(NC)"
	@command -v ansible    &>/dev/null && echo "  $(GREEN)✓ ansible$(NC)"    || echo "  $(RED)✗ ansible$(NC)"
	@command -v kind       &>/dev/null && echo "  $(GREEN)✓ kind$(NC)"       || echo "  $(RED)✗ kind$(NC)"

clean:
	docker system prune -f
	rm -rf $(TF_DIR)/.terraform $(TF_DIR)/terraform.tfstate* $(TF_DIR)/.terraform.lock.hcl
