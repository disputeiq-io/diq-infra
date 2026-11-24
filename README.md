# diq-infra

Containerized Docker Compose, Kubernetes manifests, `kind` cluster definitions, Keycloak realm configuration, and local development scripts for **DisputeIQ**.

## Option 1: Full-Stack Docker Compose (Recommended — All 9 Services + Postgres 16 + pgvector + RLS + Kafka)

Builds all 8 Java 21 Spring Boot services + React/Nginx (`diq-web` with SSE proxy) and starts the complete stack on PostgreSQL 16 + pgvector (port `5433`, non-superuser `diq_app` role enforcing Row-Level Security), Redis, Kafka, and Schema Registry:

```powershell
Set-Location D:\Projects\disputeiq\diq-infra
.\scripts\start-docker.ps1 -Seed
```

Open **http://localhost:5173** (API Gateway on `http://localhost:8080`).

Stop the containerized stack (add `-ResetVolumes` to wipe PostgreSQL data):

```powershell
.\scripts\stop-docker.ps1
```

## Option 2: Kubernetes Deployment (Docker Desktop Kubernetes or `kind`)

1. Ensure Kubernetes is enabled (e.g. Docker Desktop Settings → Kubernetes → Enable Kubernetes, or `kind create cluster --config .\kind\kind-cluster.yaml`).
2. Build images and deploy all manifests under [`k8s/`](k8s/kustomization.yaml):

```powershell
Set-Location D:\Projects\disputeiq\diq-infra
.\scripts\deploy-k8s.ps1 -Build -Seed
```

If your cluster does not auto-expose LoadBalancer on `localhost:5173`, forward the web service:

```powershell
kubectl -n disputeiq port-forward svc/diq-web 5173:5173
```

## Option 3: Local JVM / Vite Processes (H2 In-Memory or Docker Backing Services)

- Zero-Docker (`local` H2 profile): `.\scripts\start-local.ps1` → `.\scripts\seed-demo-data.ps1` → `.\scripts\stop-local.ps1`
- Hybrid (Docker Postgres/Redis/Kafka + local Gradle `bootRun`): `.\scripts\start-local.ps1 -WithDocker` → `.\scripts\stop-local.ps1 -WithDocker`
