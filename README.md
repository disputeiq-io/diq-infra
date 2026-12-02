# diq-infra

Containerized Docker Compose, Kubernetes manifests (Rancher Desktop, Docker Desktop, `kind`), Keycloak realm configuration, and local development scripts for **DisputeIQ**.

## Option 1: Kubernetes Deployment (Rancher Desktop / Docker Desktop / `kind`)

1. Start your Kubernetes cluster (e.g. **Rancher Desktop** with `kubectl config use-context rancher-desktop`, Docker Desktop Kubernetes, or `kind create cluster --config .\kind\kind-cluster.yaml`).
2. Build local container images (`:local`) and deploy all manifests under [`k8s/`](k8s/kustomization.yaml):

```powershell
Set-Location D:\Projects\disputeiq\diq-infra
.\scripts\deploy-k8s.ps1 -Build -Seed
```

If your cluster does not expose the `diq-web` `LoadBalancer` directly on `localhost:5173`, forward it:

```powershell
kubectl -n disputeiq port-forward svc/diq-web 5173:5173
```

Common cluster checks in `disputeiq` namespace:

```powershell
kubectl -n disputeiq get pods
kubectl -n disputeiq get pvc
kubectl -n disputeiq scale deployment --all --replicas=0   # pause services
```

### Persistence & Reboots (PostgreSQL PVC and Exited Containers)

- **PostgreSQL data persistence**: `postgres` mounts `postgres-data-pvc` (`5Gi`, `ReadWriteOnce`, using Rancher Desktop's default `local-path` `StorageClass`) at `/var/lib/postgresql/data` with `PGDATA=/var/lib/postgresql/data/pgdata` and `Recreate` deployment strategy so database state survives pod restarts and Windows/Rancher Desktop reboots.
- **Pre-reboot `Exited (255)` containers**: When Windows or Rancher Desktop reboots, Kubernetes recreates new pods while leaving the previous pod/sandbox containers stopped in Docker as `Exited (255)` with names like `k8s_*_disputeiq_*_0`. These are harmless historical container records from before the reboot and are cleaned up automatically by `.\scripts\remove-k8s.ps1`.

### Removing the Kubernetes Deployment

```powershell
.\scripts\remove-k8s.ps1 -WhatIf                  # preview namespace, PVC, and exited container targets
.\scripts\remove-k8s.ps1                          # delete disputeiq namespace (and PVCs) + exited k8s_*_disputeiq_* containers
.\scripts\remove-k8s.ps1 -RemoveImages            # also remove local disputeiq/* Docker images
.\scripts\remove-k8s.ps1 -KeepExitedContainers    # delete namespace/PVCs only, keeping exited Docker containers
```

## Option 2: Full-Stack Docker Compose (All 9 Services + Postgres 16 pgvector RLS + Kafka)

```powershell
Set-Location D:\Projects\disputeiq\diq-infra
.\scripts\start-docker.ps1 -Seed
```

Open **http://localhost:5173** (API Gateway on `http://localhost:8080`). Stop with `.\scripts\stop-docker.ps1` (add `-ResetVolumes` to wipe volumes).

## Option 3: Local JVM / Vite Processes

- Zero-Docker (`local` H2 profile): `.\scripts\start-local.ps1` → `.\scripts\seed-demo-data.ps1` → `.\scripts\stop-local.ps1`
- Hybrid (Docker Postgres/Redis/Kafka + local Gradle `bootRun`): `.\scripts\start-local.ps1 -WithDocker` → `.\scripts\stop-local.ps1 -WithDocker`
