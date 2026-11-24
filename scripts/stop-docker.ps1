<#
.SYNOPSIS
    Stops the full DisputeIQ Docker Compose stack.
.PARAMETER ResetVolumes
    Also deletes PostgreSQL persistent volume data.
#>
param(
    [switch]$ResetVolumes
)
$ErrorActionPreference = "Stop"

$ComposeFile = Join-Path $PSScriptRoot "..\docker\docker-compose.stack.yml"
if ($ResetVolumes) {
    docker compose -f $ComposeFile down -v --remove-orphans
} else {
    docker compose -f $ComposeFile down --remove-orphans
}
