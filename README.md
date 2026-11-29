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
kubectl -n disputeiq scale deployment --all --replicas=0   # pause services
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
