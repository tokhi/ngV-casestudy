#!/bin/bash
set -e # Exit if a command exits with a non-zero status.

CLUSTER_NAME="ngv-assignment"

echo "Creating Kind cluster with 2 workers..."
kind create cluster --name $CLUSTER_NAME --config ./scripts/kind-config.yaml

echo "Installing Calico CNI (Network Policies)..."
kubectl apply -f https://docs.projectcalico.org/manifests/calico.yaml

echo "Installing Multus CNI (multi-networking)..."
kubectl apply -f https://raw.githubusercontent.com/k8snetworkplumbingwg/multus-cni/master/deployments/multus-daemonset.yml

echo "🔧 Installing missing CNI plugins (Bridge/Macvlan) into Kind nodes..."
# Check if we are on Mac (arm64) or Intel (amd64) to get the right binary
ARCH="amd64"
if [ "$(uname -m)" = "arm64" ] || [ "$(uname -m)" = "aarch64" ]; then
    ARCH="arm64"
fi

# Loop through all nodes (control-plane and workers) and inject the plugins
# Kind nodes are lightweight and lack the 'bridge' driver Multus needs.
for node in $(kind get nodes --name $CLUSTER_NAME); do
    echo "   -> Patching node: $node"
    docker exec $node sh -c "curl -L -s https://github.com/containernetworking/plugins/releases/download/v1.3.0/cni-plugins-linux-$ARCH-v1.3.0.tgz | tar -xz -C /opt/cni/bin"
done

echo "Labeling worker nodes for Database Affinity..."
# Labeling ("db-x -> node-1" requirement)
# Find worker nodes 
workers=( $(kubectl get nodes -o name | grep -E 'worker' | sed 's|node/||') )
if [ "${#workers[@]}" -lt 2 ]; then
	echo "Expected at least 2 worker nodes, found ${#workers[@]}"
	exit 1
fi
kubectl label node "${workers[0]}" node-role.kubernetes.io/db-node-1= --overwrite
kubectl label node "${workers[1]}" node-role.kubernetes.io/db-node-2= --overwrite

echo "Waiting for cluster to be ready..."
kubectl wait --for=condition=ready nodes --all --timeout=300s

echo "Setup Complete!"
