CLUSTER_NAME := ngv-assignment
IMAGE_NAME := pod-monitor:v1

.PHONY: all setup build deploy restart logs port-forward policies clean

all: setup build deploy

# Create Cluster with Calico (needed for NetworkPolicies)
setup:
	@echo "Creating Kind cluster..."
	./scripts/setup-cluster.sh

# Build the Go Monitor App
build:
	@echo "Building Go Monitor Docker image..."
	docker build -t $(IMAGE_NAME) ./src/monitor
	# Load image into Kind
	kind load docker-image $(IMAGE_NAME) --name $(CLUSTER_NAME)
	@echo "Pulling and Loading MySQL into Kind..."
    docker pull mysql:8.0
    kind load docker-image mysql:8.0 --name $(CLUSTER_NAME)

#  Deploy everything via Helm (includes deployments + network policies)
deploy:
	@echo "Deploying via Helm (apps + network policies)..."
	helm upgrade --install full-stack ./charts/assignment-stack \
		--set monitor.image=$(IMAGE_NAME)

#  Restart deployments
restart:
	@echo "Restarting deployments..."
	kubectl rollout restart deployment/web
	kubectl rollout restart deployment/monitor

#  View monitor logs
logs:
	@echo "Streaming monitor logs..."
	kubectl logs -l app=monitor -f

#  Port forward to web service
port-forward:
	@echo "Forwarding localhost:8080 to web service..."
	kubectl port-forward svc/web 8080:80

#  View network policies
policies:
	@echo "Network policies:"
	kubectl get networkpolicies
	@echo "\nPolicy details:"
	kubectl describe networkpolicy

# Cleanup
clean:
	kind delete cluster --name $(CLUSTER_NAME)
