# Architecture Overview
This project implements a secure, microservices-based application on a local Kind Kubernetes cluster. 

The architecture consists of three core components:

- Web Service: An HTTP frontend acting as the entry point.
- MySQL Database: Persistent storage (v8.0) for the application.
- Go Monitor: A custom Go application developed to track and log pod activities.

The infrastructure is orchestrated using Helm, with Calico CNI installed to enforce strict NetworkPolicies that isolate traffic between the web, monitor, and database layers.

[Click here to see the diagram](https://excalidraw.com/#json=GWVSJTGWD4xPO-TXh_4-j,NWzh15aitvSJ4een3S4yig)


## Project Setup & Makefile Guide
This project is automated using a Makefile to ensure an easy setup

**Quick Start**

To install dependencies and build the project immediately, run:

```
make all
```

### How to Verify Features
Once the project is running, use these commands to verify specific functionality:

**Application Logic & Logs:**

Check the logs of the custom Go Monitor application:
```
make logs
```

**Access the Web Application:**

Forwards the web service to your local machine (http://localhost:8080):
```
make port-forward
```
**Inspect Network Policies:**

To verify that NetworkPolicies are correctly applied (Calico CNI), view the active policies and their details:
```
make policies
```
**Test Deployment Updates:**

To trigger a rollout restart of the deployments to verify configuration changes:
```
make restart
```
### Command Reference
`make setup`	Provisions Kind cluster with Calico CNI (required for NetPol).

`make build`	Builds pod-monitor image and loads it + MySQL into Kind.

`make deploy`	Installs/Upgrades the Helm chart assignment-stack.

`make logs`	Streams logs from the monitor pod.

`make port-forward`	Exposes svc/web on port 8080.

`make clean`	Deletes the Kind cluster and cleans up resources.

**To tear down the setup:**
```
make clean
```

## Internal Application Flow:
- Web Pods (Nginx + Custom Config) initiate connection.
- Network Policy (db-access-control) checks traffic.
- Allow: Only webserver can connect to db port 3306.
- Deny: All other traffic.
- One db replicas per each node
  ```
    kubectl get pods -o wide -l group=db-cluster
  ```
- Web pod should be able to initate connect to db
  ```
  kubectl exec -it  pod -- sh
  
  # make sure netcat-openbsd installed on the pod
  nc -zv db-ip 3306
  ```
- DB Pods (StatefulSet) receive data.

**Storage & DR:**
- DB Pods ➝ Mount PersistentVolumeClaim (Data).
- CronJob ➝ Mounts Backup PVC ➝ Dumps SQL every 2 mins.
- Network Segmentation (Multus):

Specific DB replica on each node:
```
kubectl get pods -o wide -l group=db-cluster
```

Web Pods have two interfaces:
- eth0 (`10.244.x.x`): Standard K8s traffic.
- net1 (`192.168.100.x`): Secondary High-Performance Network.

**Custome configuration on the webserver**
```
kubectl run test-curl --image=curlimages/curl --restart=Never --rm -it -- sh

# run below command on the pod
curl -I http://web
```
## Observability
- Go Monitor Pod ➝ Talks to K8s API Server (via RBAC) to log Pod events.

## backup Cron jobs

```
kubectl get cronjobs
# You should see backup-db-x and backup-db-y

# Create a viewer pod to verify
kubectl run backup-viewer --image=alpine --restart=Never --overrides='
{
  "spec": {
    "containers": [
        {
            "name": "viewer",
            "image": "alpine",
            "command": ["sleep", "3600"],
            "volumeMounts": [{
                "mountPath": "/backups",
                "name": "backup-volume"
            }]
        }
    ],
    "volumes": [
        {
            "name": "backup-volume",
            "persistentVolumeClaim": {
                "claimName": "backup-storage"
            }
        }
    ]
  }
}'
```
check the backups:
```
kubectl exec -it backup-viewer -- ls -l /backups/
```

**Network definition:**

`kubectl get network-attachment-definitions`

check the secondary-net:
```
kubectl get pod web-pod -o yaml | grep networks
```
**Connecting web pod to a new network:**
```
kubectl exec -it web-7d68cb4666-rttfj -- cat /proc/net/dev
```

**Load balancer verification**

temporary curl pod:
```
kubectl run test-curl --image=curlimages/curl --restart=Never --rm -it -- sh
```
run this on the pod:
```
for i in $(seq 1 10); do curl -s http://web | grep "Pod Name"; done
```




