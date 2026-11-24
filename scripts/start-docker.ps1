<#
.SYNOPSIS
    Builds bootJar artifacts and launches the full DisputeIQ containerized stack via Docker Compose
    backed by PostgreSQL 16 + pgvector + Row-Level Security, Redis, Kafka, and Schema Registry.
.PARAMETER Seed
    Automatically seeds sample multi-tenant disputes, evidence, RAG playbooks, and AI triage runs.
.PARAMETER ResetVolumes
    Tears down existing Docker Compose volumes before starting so PostgreSQL init.sql runs fresh.
#>
param(
    [switch]$Seed,
    [switch]$ResetVolumes
)
$ErrorActionPreference = "Stop"

$Root = Resolve-Path (Join-Path $PSScriptRoot "..\..")
$ComposeFile = Join-Path $PSScriptRoot "..\docker\docker-compose.stack.yml"

& (Join-Path $Root "diq-standards\scripts\ensure-toolchain.ps1")

if ($ResetVolumes) {
    Write-Host "Resetting existing Docker Compose containers and volumes..."
    docker compose -f $ComposeFile down -v --remove-orphans
}

foreach ($lib in @("diq-event-schemas", "diq-platform-libs")) {
    Write-Host "Publishing $lib to mavenLocal..."
    Push-Location (Join-Path $Root $lib)
    & .\gradlew.bat publishToMavenLocal --no-daemon -q
    if ($LASTEXITCODE -ne 0) { Pop-Location; exit $LASTEXITCODE }
    Pop-Location
}

$javaServices = @(
    "diq-tenant-service",
    "diq-dispute-service",
    "diq-document-service",
    "diq-knowledge-service",
    "diq-agent-service",
    "diq-notification-service",
    "diq-gateway",
    "diq-network-simulator"
)

foreach ($svc in $javaServices) {
    Write-Host "Building bootJar for $svc..."
    Push-Location (Join-Path $Root $svc)
    & .\gradlew.bat bootJar -x test --no-daemon -q
    if ($LASTEXITCODE -ne 0) { Pop-Location; exit $LASTEXITCODE }
    Pop-Location
}

Write-Host "Building and starting full DisputeIQ Docker Compose stack..."
docker compose -f $ComposeFile up -d --build --wait
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

if ($Seed) {
    Write-Host "Seeding initial demo data against Docker Gateway (http://localhost:8080)..."
    & (Join-Path $PSScriptRoot "seed-demo-data.ps1") -GatewayUrl "http://localhost:8080"
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

Write-Host ""
Write-Host "DisputeIQ Docker Compose stack is healthy!"
Write-Host "  Web UI (Nginx + SSE):   http://localhost:5173"
Write-Host "  API Gateway:            http://localhost:8080"
Write-Host "  PostgreSQL 16 + RLS:    localhost:5433 (user: diq_app)"
Write-Host "  Stop stack:             .\scripts\stop-docker.ps1"
