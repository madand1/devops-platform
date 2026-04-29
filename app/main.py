"""
main.py - Infrastructure Dashboard
Muestra en tiempo real: nodos K8s, pods, servicios y métricas del cluster.
Útil para cualquier equipo DevOps que quiera visibilidad rápida.

Author: Andrés Morales González (@madand1)
"""

import os
import time
import logging
from datetime import datetime

from flask import Flask, jsonify, render_template_string
from kubernetes import client, config
from prometheus_client import Counter, Histogram, generate_latest, CONTENT_TYPE_LATEST

# ── Logging ───────────────────────────────────────────────────────────────────
logging.basicConfig(level=logging.INFO,
                    format="%(asctime)s [%(levelname)s] %(message)s")
logger = logging.getLogger("infra-dashboard")

# ── App ───────────────────────────────────────────────────────────────────────
app = Flask(__name__)

# ── K8s client ───────────────────────────────────────────────────────────────
def get_k8s_clients():
    try:
        config.load_incluster_config()          # dentro del cluster
        logger.info("K8s: in-cluster config loaded")
    except Exception:
        config.load_kube_config()               # local (para desarrollo)
        logger.info("K8s: kubeconfig loaded")
    return client.CoreV1Api(), client.AppsV1Api()

try:
    core_v1, apps_v1 = get_k8s_clients()
    K8S_AVAILABLE = True
except Exception as e:
    logger.warning(f"K8s not available: {e}. Running in demo mode.")
    K8S_AVAILABLE = False
    core_v1, apps_v1 = None, None

# ── Prometheus Metrics ────────────────────────────────────────────────────────
REQ_COUNT = Counter("dashboard_requests_total", "Total requests", ["endpoint"])
REQ_LATENCY = Histogram("dashboard_request_seconds", "Request latency", ["endpoint"])

# ── K8s Data Fetchers ─────────────────────────────────────────────────────────
def get_nodes():
    if not K8S_AVAILABLE:
        return _demo_nodes()
    try:
        nodes = core_v1.list_node().items
        result = []
        for n in nodes:
            conditions = {c.type: c.status for c in n.status.conditions}
            allocatable = n.status.allocatable or {}
            result.append({
                "name":    n.metadata.name,
                "role":    "control-plane" if "node-role.kubernetes.io/control-plane"
                           in (n.metadata.labels or {}) else "worker",
                "status":  "Ready" if conditions.get("Ready") == "True" else "NotReady",
                "cpu":     allocatable.get("cpu", "?"),
                "memory":  allocatable.get("memory", "?"),
                "version": n.status.node_info.kubelet_version,
                "os":      n.status.node_info.os_image,
                "age":     str(n.metadata.creation_timestamp)[:10] if n.metadata.creation_timestamp else "?",
            })
        return result
    except Exception as e:
        logger.error(f"get_nodes error: {e}")
        return _demo_nodes()

def get_pods():
    if not K8S_AVAILABLE:
        return _demo_pods()
    try:
        pods = core_v1.list_pod_for_all_namespaces().items
        result = []
        for p in pods:
            restarts = 0
            if p.status.container_statuses:
                restarts = sum(c.restart_count for c in p.status.container_statuses)
            result.append({
                "name":      p.metadata.name,
                "namespace": p.metadata.namespace,
                "status":    p.status.phase or "Unknown",
                "node":      p.spec.node_name or "?",
                "restarts":  restarts,
                "age":       str(p.metadata.creation_timestamp)[:10]
                             if p.metadata.creation_timestamp else "?",
            })
        return sorted(result, key=lambda x: x["namespace"])
    except Exception as e:
        logger.error(f"get_pods error: {e}")
        return _demo_pods()

def get_deployments():
    if not K8S_AVAILABLE:
        return _demo_deployments()
    try:
        deps = apps_v1.list_deployment_for_all_namespaces().items
        result = []
        for d in deps:
            ready   = d.status.ready_replicas or 0
            desired = d.spec.replicas or 0
            result.append({
                "name":      d.metadata.name,
                "namespace": d.metadata.namespace,
                "ready":     ready,
                "desired":   desired,
                "healthy":   ready == desired,
            })
        return result
    except Exception as e:
        logger.error(f"get_deployments error: {e}")
        return _demo_deployments()

# ── Demo data (cuando K8s no está disponible) ─────────────────────────────────
def _demo_nodes():
    return [
        {"name": "devops-platform-control-plane", "role": "control-plane",
         "status": "Ready", "cpu": "4", "memory": "8Gi",
         "version": "v1.30.0", "os": "Ubuntu 22.04", "age": "2024-01-01"},
        {"name": "devops-platform-worker",  "role": "worker",
         "status": "Ready", "cpu": "2", "memory": "4Gi",
         "version": "v1.30.0", "os": "Ubuntu 22.04", "age": "2024-01-01"},
        {"name": "devops-platform-worker2", "role": "worker",
         "status": "Ready", "cpu": "2", "memory": "4Gi",
         "version": "v1.30.0", "os": "Ubuntu 22.04", "age": "2024-01-01"},
    ]

def _demo_pods():
    return [
        {"name": "infra-dashboard-7d9b-xk2p", "namespace": "devops-platform",
         "status": "Running", "node": "devops-platform-worker", "restarts": 0, "age": "2024-01-01"},
        {"name": "prometheus-0", "namespace": "monitoring",
         "status": "Running", "node": "devops-platform-worker2", "restarts": 0, "age": "2024-01-01"},
        {"name": "grafana-6f8c-lm9q", "namespace": "monitoring",
         "status": "Running", "node": "devops-platform-worker", "restarts": 1, "age": "2024-01-01"},
        {"name": "coredns-5d78c9869-abc12", "namespace": "kube-system",
         "status": "Running", "node": "devops-platform-control-plane", "restarts": 0, "age": "2024-01-01"},
    ]

def _demo_deployments():
    return [
        {"name": "infra-dashboard", "namespace": "devops-platform",
         "ready": 2, "desired": 2, "healthy": True},
        {"name": "grafana", "namespace": "monitoring",
         "ready": 1, "desired": 1, "healthy": True},
    ]

# ── Dashboard HTML ─────────────────────────────────────────────────────────────
DASHBOARD = """
<!DOCTYPE html>
<html lang="es">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>Infrastructure Dashboard</title>
  <meta http-equiv="refresh" content="20">
  <style>
    *{box-sizing:border-box;margin:0;padding:0}
    body{font-family:'Segoe UI',sans-serif;background:#0d1117;color:#e6edf3;min-height:100vh}
    header{background:#161b22;padding:1.2rem 2rem;border-bottom:1px solid #30363d;
           display:flex;justify-content:space-between;align-items:center}
    header h1{color:#58a6ff;font-size:1.3rem}
    header .sub{font-size:.8rem;color:#484f58}
    .grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(130px,1fr));gap:1rem;padding:1.5rem 2rem}
    .card{background:#161b22;border-radius:8px;padding:1.1rem;text-align:center;border:1px solid #30363d}
    .card .n{font-size:2rem;font-weight:700}
    .card .l{font-size:.75rem;color:#8b949e;margin-top:4px}
    .green{color:#3fb950}.red{color:#f85149}.blue{color:#58a6ff}.orange{color:#e3b341}
    section{padding:0 2rem 1.5rem}
    section h2{font-size:.8rem;color:#8b949e;text-transform:uppercase;
               letter-spacing:1px;margin-bottom:.8rem;padding-top:.5rem}
    table{width:100%;border-collapse:collapse;background:#161b22;
          border-radius:8px;overflow:hidden;margin-bottom:1.5rem}
    th{background:#0d1117;padding:.65rem 1rem;text-align:left;
       font-size:.75rem;color:#8b949e;text-transform:uppercase;letter-spacing:.4px}
    td{padding:.75rem 1rem;border-top:1px solid #21262d;font-size:.85rem}
    .badge{display:inline-block;padding:2px 8px;border-radius:999px;font-size:.72rem;font-weight:600}
    .up{background:#0d3320;color:#3fb950}.down{background:#2d0f0e;color:#f85149}
    .cp{background:#0c2d6b;color:#58a6ff}.wk{background:#1c1c1c;color:#8b949e}
    .ok{color:#3fb950}.warn{color:#e3b341}.err{color:#f85149}
    footer{text-align:center;color:#484f58;font-size:.75rem;padding:1.5rem}
    a{color:#58a6ff;text-decoration:none}
  </style>
</head>
<body>
  <header>
    <h1>Infrastructure Dashboard</h1>
    <div class="sub">Cluster: {{ cluster_name }}  ·  Auto-refresh: 20s  ·  {{ now }}</div>
  </header>

  <!-- Summary cards -->
  <div class="grid">
    <div class="card"><div class="n blue">{{ nodes|length }}</div><div class="l">Nodes</div></div>
    <div class="card"><div class="n green">{{ nodes|selectattr('status','eq','Ready')|list|length }}</div><div class="l">Nodes Ready</div></div>
    <div class="card"><div class="n blue">{{ pods|length }}</div><div class="l">Pods Total</div></div>
    <div class="card"><div class="n green">{{ pods|selectattr('status','eq','Running')|list|length }}</div><div class="l">Pods Running</div></div>
    <div class="card"><div class="n orange">{{ deployments|length }}</div><div class="l">Deployments</div></div>
    <div class="card"><div class="n {% if deployments|selectattr('healthy')|list|length == deployments|length %}green{% else %}red{% endif %}">
      {{ deployments|selectattr('healthy')|list|length }}/{{ deployments|length }}</div>
      <div class="l">Deps Healthy</div></div>
  </div>

  <!-- Nodes -->
  <section>
    <h2>Nodes</h2>
    <table>
      <thead><tr><th>Name</th><th>Role</th><th>Status</th><th>CPU</th><th>Memory</th><th>Version</th><th>OS</th></tr></thead>
      <tbody>
        {% for n in nodes %}
        <tr>
          <td><strong>{{ n.name }}</strong></td>
          <td><span class="badge {% if n.role == 'control-plane' %}cp{% else %}wk{% endif %}">{{ n.role }}</span></td>
          <td><span class="badge {% if n.status == 'Ready' %}up{% else %}down{% endif %}">{{ n.status }}</span></td>
          <td class="blue">{{ n.cpu }}</td>
          <td>{{ n.memory }}</td>
          <td style="color:#8b949e">{{ n.version }}</td>
          <td style="color:#8b949e;font-size:.8rem">{{ n.os }}</td>
        </tr>
        {% endfor %}
      </tbody>
    </table>

    <!-- Deployments -->
    <h2>Deployments</h2>
    <table>
      <thead><tr><th>Name</th><th>Namespace</th><th>Ready</th><th>Health</th></tr></thead>
      <tbody>
        {% for d in deployments %}
        <tr>
          <td><strong>{{ d.name }}</strong></td>
          <td style="color:#8b949e">{{ d.namespace }}</td>
          <td><span class="{% if d.healthy %}ok{% else %}err{% endif %}">{{ d.ready }}/{{ d.desired }}</span></td>
          <td><span class="badge {% if d.healthy %}up{% else %}down{% endif %}">
            {% if d.healthy %}Healthy{% else %}Degraded{% endif %}</span></td>
        </tr>
        {% endfor %}
      </tbody>
    </table>

    <!-- Pods -->
    <h2>Pods</h2>
    <table>
      <thead><tr><th>Name</th><th>Namespace</th><th>Status</th><th>Node</th><th>Restarts</th></tr></thead>
      <tbody>
        {% for p in pods %}
        <tr>
          <td>{{ p.name }}</td>
          <td style="color:#8b949e">{{ p.namespace }}</td>
          <td><span class="badge {% if p.status == 'Running' %}up{% elif p.status == 'Pending' %}warn{% else %}down{% endif %}">{{ p.status }}</span></td>
          <td style="color:#8b949e;font-size:.8rem">{{ p.node }}</td>
          <td class="{% if p.restarts == 0 %}ok{% elif p.restarts < 5 %}warn{% else %}err{% endif %}">{{ p.restarts }}</td>
        </tr>
        {% endfor %}
      </tbody>
    </table>
  </section>

  <footer>
    Infrastructure Dashboard · Andrés Morales González ·
    <a href="/api/v1/cluster">API</a> · <a href="/metrics">Metrics</a> ·
    Provisioned with Terraform + Configured with Ansible
  </footer>
</body>
</html>
"""

# ── Routes ────────────────────────────────────────────────────────────────────
@app.route("/")
def dashboard():
    REQ_COUNT.labels(endpoint="/").inc()
    nodes       = get_nodes()
    pods        = get_pods()
    deployments = get_deployments()

    ready  = sum(1 for n in nodes if n["status"] == "Ready")
    running = sum(1 for p in pods if p["status"] == "Running")

    return render_template_string(
        DASHBOARD,
        nodes       = nodes,
        pods        = pods,
        deployments = deployments,
        cluster_name = os.getenv("CLUSTER_NAME", "devops-platform"),
        now         = datetime.utcnow().strftime("%Y-%m-%d %H:%M UTC"),
    )

@app.route("/health/live")
def live():
    return jsonify({"status": "alive"}), 200

@app.route("/health/ready")
def ready():
    return jsonify({"status": "ready", "k8s": K8S_AVAILABLE}), 200

@app.route("/metrics")
def metrics():
    return generate_latest(), 200, {"Content-Type": CONTENT_TYPE_LATEST}

@app.route("/api/v1/cluster")
def api_cluster():
    REQ_COUNT.labels(endpoint="/api/v1/cluster").inc()
    nodes       = get_nodes()
    pods        = get_pods()
    deployments = get_deployments()
    return jsonify({
        "cluster":     os.getenv("CLUSTER_NAME", "devops-platform"),
        "nodes":       nodes,
        "pods":        pods,
        "deployments": deployments,
        "summary": {
            "nodes_ready":       sum(1 for n in nodes if n["status"] == "Ready"),
            "pods_running":      sum(1 for p in pods if p["status"] == "Running"),
            "deployments_healthy": sum(1 for d in deployments if d["healthy"]),
        },
        "generated_at": datetime.utcnow().isoformat(),
    }), 200

if __name__ == "__main__":
    port = int(os.getenv("PORT", 8080))
    logger.info(f"Starting Infrastructure Dashboard on :{port}")
    app.run(host="0.0.0.0", port=port, debug=False)
