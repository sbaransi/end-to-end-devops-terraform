#!/bin/bash
# Runs once, as root, on the first boot of the "builder" instance (Amazon Linux 2023).
# Installs Docker, Docker Compose, Git, K3s and Argo CD. Log: /var/log/user-data.log
set -euxo pipefail
exec > >(tee /var/log/user-data.log) 2>&1

# 1. Update the package manager
dnf update -y

# 2. Install Docker and Git, start Docker now and on every boot
dnf install -y docker git
systemctl enable --now docker

# 3. Install Docker Compose (v2 plugin, used as "docker compose")
COMPOSE_VERSION="v2.29.7"
mkdir -p /usr/local/lib/docker/cli-plugins
curl -fsSL "https://github.com/docker/compose/releases/download/${COMPOSE_VERSION}/docker-compose-linux-x86_64" \
  -o /usr/local/lib/docker/cli-plugins/docker-compose
chmod +x /usr/local/lib/docker/cli-plugins/docker-compose

# 4. Let ec2-user run docker without sudo
usermod -aG docker ec2-user

# 5. Verify
docker --version
docker compose version
echo "user-data finished: Docker and Docker Compose are installed"

# 6. Install K3s (single-node Kubernetes)
curl -sfL https://get.k3s.io | sh -

# 7. Wait until the node is Ready
until k3s kubectl get nodes | grep -q " Ready"; do
  echo "waiting for the K3s node to be Ready..."
  sleep 5
done
k3s kubectl get nodes

# 8. Let ec2-user use kubectl with the K3s kubeconfig
mkdir -p /home/ec2-user/.kube
cp /etc/rancher/k3s/k3s.yaml /home/ec2-user/.kube/config
chown -R ec2-user:ec2-user /home/ec2-user/.kube
chmod 600 /home/ec2-user/.kube/config
echo 'export KUBECONFIG=/home/ec2-user/.kube/config' >> /home/ec2-user/.bashrc

# 9. Install Argo CD
k3s kubectl create namespace argocd
k3s kubectl apply -n argocd --server-side --force-conflicts -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml
echo "user-data finished: K3s and Argo CD are installed"
