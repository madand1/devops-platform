# Inventario Ansible generado automáticamente por Terraform
# Cluster: ${cluster_name}
# NO editar manualmente — se regenera en cada terraform apply

all:
  vars:
    kubeconfig: ${kubeconfig_path}
    ansible_connection: local    # Los nodos Kind corren en Docker local

  children:
    k8s_cluster:
      vars:
        cluster_name: ${cluster_name}
      hosts:
        control_plane:
          ansible_host: localhost
          node_role: control-plane
          node_name: ${cluster_name}-control-plane

%{ for i in range(worker_nodes) ~}
        worker_${i + 1}:
          ansible_host: localhost
          node_role: worker
          node_name: ${cluster_name}-worker${i > 0 ? i + 1 : ""}
%{ endfor ~}

    local:
      hosts:
        localhost:
          ansible_connection: local
          ansible_python_interpreter: /usr/bin/python3
