<#
.SYNOPSIS
    Deploys the full DisputeIQ stack onto the active Kubernetes context (Docker Desktop K8s or kind).
.PARAMETER Build
    Builds local container images first before deploying Kustomize manifests.
.PARAMETER Seed
    Port-forwards diq-gateway momentarily or seeds via localhost:8080 if reachable.
#>
param(
    [switch]$Build,
    [switch]$Seed
)
$ErrorActionPreference = "Stop"

$Root = Resolve-Path (Join-Path $PSScriptRoot "..\..")
$K8sDir = Join-Path $PSScriptRoot "..\k8s"
$ComposeFile = Join-Path $PSScriptRoot "..\docker\docker-compose.stack.yml"

kubectl cluster-info | Out-Null
if ($LASTEXITCODE -ne 0) {
    throw "No active Kubernetes cluster context found. Run 'kubectl config use-context rancher-desktop' (and 'docker context use default'), enable Kubernetes in Docker Desktop, or create a kind cluster."
}

$existingDeployments = kubectl -n disputeiq get deployments -o name 2>$null
if ($Build) {
    & (Join-Path $Root "diq-standards\scripts\ensure-toolchain.ps1")
    foreach ($lib in @("diq-event-schemas", "diq-platform-libs")) {
        Push-Location (Join-Path $Root $lib)
        & .\gradlew.bat publishToMavenLocal --no-daemon -q
        if ($LASTEXITCODE -ne 0) { Pop-Location; exit $LASTEXITCODE }
        Pop-Location
    }
    foreach ($svc in @(
        "diq-tenant-service", "diq-dispute-service", "diq-document-service",
        "diq-knowledge-service", "diq-agent-service", "diq-notification-service",
        "diq-gateway", "diq-network-simulator"
    )) {
        Push-Location (Join-Path $Root $svc)
        & .\gradlew.bat bootJar -x test --no-daemon -q
        if ($LASTEXITCODE -ne 0) { Pop-Location; exit $LASTEXITCODE }
        Pop-Location
    }
    docker compose -f $ComposeFile build
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

kubectl apply -k $K8sDir
if ($Build -and $existingDeployments) {
    Write-Host "Restarting app deployments to pick up newly built ':local' images..."
    foreach ($dep in @(
        "diq-tenant-service", "diq-dispute-service", "diq-document-service",
        "diq-knowledge-service", "diq-agent-service", "diq-notification-service",
        "diq-gateway", "diq-network-simulator", "diq-web"
    )) {
        kubectl -n disputeiq rollout restart "deployment/$dep" | Out-Null
    }
}
foreach ($dep in @(
    "postgres", "redis", "kafka", "diq-tenant-service", "diq-dispute-service",
    "diq-document-service", "diq-knowledge-service", "diq-agent-service",
    "diq-notification-service", "diq-gateway", "diq-network-simulator", "diq-web"
)) {
    Write-Host "Waiting for deployment/$dep..."
    kubectl -n disputeiq rollout status "deployment/$dep" --timeout=180s
}

if ($Seed) {
    $pf = Start-Process -FilePath "kubectl" -ArgumentList "-n", "disputeiq", "port-forward", "svc/diq-gateway", "8080:8080" -PassThru -WindowStyle Hidden
    try {
        Start-Sleep -Seconds 3
        & (Join-Path $PSScriptRoot "seed-demo-data.ps1") -GatewayUrl "http://localhost:8080"
    } finally {
        if ($null -ne $pf -and -not $pf.HasExited) { Stop-Process -Id $pf.Id -Force }
    }
}

Write-Host ""
Write-Host "DisputeIQ deployed to Kubernetes namespace 'disputeiq'!"
Write-Host "  If using Docker Desktop Kubernetes, open http://localhost:5173 (LoadBalancer on port 5173)"
Write-Host "  Or run: kubectl -n disputeiq port-forward svc/diq-web 5173:5173"
