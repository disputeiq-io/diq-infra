<#
.SYNOPSIS
    Removes the DisputeIQ Kubernetes deployment, its PVCs/namespace, exited k8s containers, and optionally local images.
.PARAMETER Context
    Kubernetes context to target. Defaults to 'rancher-desktop'.
.PARAMETER Namespace
    Kubernetes namespace to delete. Defaults to 'disputeiq'.
.PARAMETER RemoveImages
    Also removes local 'disputeiq/*' Docker images.
.PARAMETER KeepExitedContainers
    Skips removing exited pre-reboot Docker containers belonging to the target namespace.
#>
[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Medium')]
param(
    [string]$Context = "rancher-desktop",
    [string]$Namespace = "disputeiq",
    [switch]$RemoveImages,
    [switch]$KeepExitedContainers
)

$ErrorActionPreference = "Stop"

if (-not (Get-Command kubectl -ErrorAction SilentlyContinue)) {
    throw "kubectl was not found on PATH."
}

$nsLines = @(kubectl --context $Context get namespace $Namespace --ignore-not-found | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
if ($LASTEXITCODE -ne 0) {
    throw "Failed to check namespace '$Namespace' on context '$Context' (exit code $LASTEXITCODE)."
}

if ($nsLines.Count -gt 0) {
    if ($PSCmdlet.ShouldProcess("namespace/$Namespace on context $Context", "Delete Kubernetes namespace and all PVCs/resources")) {
        kubectl --context $Context delete namespace $Namespace --wait=true --timeout=180s
        if ($LASTEXITCODE -ne 0) {
            throw "Failed to delete namespace '$Namespace' on context '$Context' (exit code $LASTEXITCODE)."
        }
    }
} else {
    Write-Host "Namespace '$Namespace' does not exist on context '$Context'."
}

if (-not $KeepExitedContainers) {
    if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
        Write-Warning "docker was not found on PATH; skipping exited container cleanup."
    } else {
        $escapedNamespace = [regex]::Escape($Namespace)
        $containerPattern = "^k8s_.*_${escapedNamespace}_"
        $exitedLines = @(docker ps -a --filter "status=exited" --format "{{.ID}} {{.Names}}")
        if ($LASTEXITCODE -ne 0) {
            throw "Failed to query exited Docker containers (exit code $LASTEXITCODE)."
        }

        $ids = @()
        foreach ($line in $exitedLines) {
            if ([string]::IsNullOrWhiteSpace($line)) {
                continue
            }
            $parts = $line.Trim() -split '\s+', 2
            if ($parts.Count -eq 2 -and $parts[1] -match $containerPattern) {
                $ids += $parts[0]
            }
        }

        if ($ids.Count -gt 0) {
            if ($PSCmdlet.ShouldProcess("Exited Kubernetes containers ($($ids.Count))", "docker rm -f")) {
                docker rm -f @ids
                if ($LASTEXITCODE -ne 0) {
                    throw "Failed to remove exited Kubernetes containers (exit code $LASTEXITCODE)."
                }
            }
        } else {
            Write-Host "No exited Kubernetes containers found for namespace '$Namespace'."
        }
    }
}

if ($RemoveImages) {
    if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
        Write-Warning "docker was not found on PATH; skipping local image cleanup."
    } else {
        $rawImgIds = @(docker images "disputeiq/*" -q)
        if ($LASTEXITCODE -ne 0) {
            throw "Failed to query local disputeiq/* Docker images (exit code $LASTEXITCODE)."
        }
        $imgIds = @($rawImgIds | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Sort-Object -Unique)

        if ($imgIds.Count -gt 0) {
            if ($PSCmdlet.ShouldProcess("Local disputeiq/* images ($($imgIds.Count))", "docker rmi -f")) {
                docker rmi -f @imgIds
                if ($LASTEXITCODE -ne 0) {
                    throw "Failed to remove local disputeiq/* Docker images (exit code $LASTEXITCODE)."
                }
            }
        } else {
            Write-Host "No local disputeiq/* Docker images found."
        }
    }
}
