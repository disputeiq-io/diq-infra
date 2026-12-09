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

### Service Mesh (Istio Ambient Mesh)

Optionally install Istio Ambient Mesh (`1.24.3`) via Helm, enroll the `disputeiq` namespace (`istio.io/dataplane-mode=ambient`), and enforce `STRICT` mTLS via `PeerAuthentication`:

```powershell
.\scripts\install-istio-ambient.ps1 -WhatIf   # preview Helm and kubectl changes
.\scripts\install-istio-ambient.ps1           # install istio-base, istiod, istio-cni, ztunnel + STRICT PeerAuthentication
```

### Configuration, KRaft Kafka & Optional AI/Embedding Keys

Both Kubernetes ([`k8s/01-data-services.yaml`](k8s/01-data-services.yaml) + [`k8s/00-namespace-config.yaml`](k8s/00-namespace-config.yaml)) and Docker Compose ([`docker/docker-compose.stack.yml`](docker/docker-compose.stack.yml)) run single-node **KRaft Apache Kafka** (`apache/kafka:3.9.0`, ZooKeeper-free) on `kafka:9092`:

- **Event streaming**: `DIQ_KAFKA_ENABLED: "true"` and `SPRING_KAFKA_BOOTSTRAP_SERVERS: "kafka:9092"` enable transactional outbox relay and consumer processing in `diq-dispute-service` and `diq-notification-service`.
- **Optional LLM / Embedding providers**: `DIQ_AI_PROVIDER: "deterministic"` (`diq-agent-service`) and `DIQ_AI_EMBEDDING_PROVIDER: "deterministic"` (`diq-knowledge-service`) keep local runs deterministic without external API keys. Override in `diq-config` or Compose (with `DIQ_AI_BASE_URL`, `DIQ_AI_MODEL`, `DIQ_AI_EMBEDDING_BASE_URL`, `DIQ_AI_EMBEDDING_MODEL`, `DIQ_AI_API_KEY`) to target Ollama or an OpenAI-compatible endpoint.
- **Seed demo payloads**: [`sample-data/sample-payloads.json`](sample-data/sample-payloads.json) provides multi-tenant synthetic CardNet disputes (`CN-DEMO-2026-1001`..`CN-DEMO-2026-1003` for `alpha`, `CN-DEMO-2026-2001`..`CN-DEMO-2026-2002` for `beta`), evidence documents, and playbooks seeded via `.\scripts\seed-demo-data.ps1`.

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

## Option 2: Full-Stack Docker Compose (All 9 Services + Postgres 16 pgvector RLS + KRaft Kafka)

```powershell
Set-Location D:\Projects\disputeiq\diq-infra
.\scripts\start-docker.ps1 -Seed
```

Open **http://localhost:5173** (API Gateway on `http://localhost:8080`). Stop with `.\scripts\stop-docker.ps1` (add `-ResetVolumes` to wipe volumes).

## Option 3: Local JVM / Vite Processes

- Zero-Docker (`local` H2 profile): `.\scripts\start-local.ps1` → `.\scripts\seed-demo-data.ps1` → `.\scripts\stop-local.ps1`
- Hybrid (Docker Postgres/Redis/Kafka + local Gradle `bootRun`): `.\scripts\start-local.ps1 -WithDocker` → `.\scripts\stop-local.ps1 -WithDocker`

## Option 4: Tilt Inner-Loop Development (Kubernetes + Live Update)

[`Tiltfile`](Tiltfile) orchestrates the Kubernetes Kustomize stack under [`k8s/`](k8s/kustomization.yaml) for `rancher-desktop`, `docker-desktop`, and `kind-disputeiq` with fast `live_update` container syncs:

```powershell
Set-Location D:\Projects\disputeiq\diq-infra
tilt up
```

- **Port-forwards**: `diq-web` at `http://localhost:5173` (`5173:80`) and `diq-gateway` at `http://localhost:8080` (`8080:8080`).
- **Live updates**:
  - `disputeiq/diq-web:local`: syncs `../diq-web/dist` to `/usr/share/nginx/html` (run `npm run build` in `../diq-web` or rebuild on source changes).
  - All 8 Java services (`diq-gateway`, `diq-dispute-service`, `diq-document-service`, `diq-knowledge-service`, `diq-agent-service`, `diq-notification-service`, `diq-tenant-service`, `diq-network-simulator`): syncs `../<service>/build/libs/<service>-0.1.0-SNAPSHOT.jar` to `/app/app.jar` and restarts the container after running `.\gradlew.bat bootJar`.
- **Toolchain & manual seeding**: `check-jdk21-and-gradle` validates JDK 21 / Gradle on startup; `seed-demo-data` is configured with `auto_init=False` and `TRIGGER_MODE_MANUAL` — trigger it from the Tilt UI (`http://localhost:10350`) or run `tilt trigger seed-demo-data` once `diq-gateway` is ready.
- **Teardown**: Press `Ctrl+C` and run `tilt down` when finished.
