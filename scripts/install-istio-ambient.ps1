<#
.SYNOPSIS
    Installs Istio Ambient Mesh via Helm, labels the target namespace for ambient mode,
    and applies a STRICT PeerAuthentication mTLS policy.
.PARAMETER Context
    Kubernetes context to target. Defaults to 'rancher-desktop'.
.PARAMETER Namespace
    Kubernetes namespace to enroll in ambient mode. Defaults to 'disputeiq'.
.PARAMETER IstioVersion
    Istio Helm chart version to install/upgrade. Defaults to '1.24.3'.
#>
[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Medium')]
param(
    [string]$Context = "rancher-desktop",
    [string]$Namespace = "disputeiq",
    [string]$IstioVersion = "1.24.3"
)

$ErrorActionPreference = "Stop"

if (-not (Get-Command helm -ErrorAction SilentlyContinue)) {
    throw "helm was not found on PATH."
}
if (-not (Get-Command kubectl -ErrorAction SilentlyContinue)) {
    throw "kubectl was not found on PATH."
}

$repoUrl = "https://istio-release.storage.googleapis.com/charts"

if ($PSCmdlet.ShouldProcess("Helm repo 'istio' ($repoUrl)", "Add and update Istio Helm repository")) {
    helm repo add istio $repoUrl --force-update
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to add Istio Helm repository (exit code $LASTEXITCODE)."
    }
    helm repo update istio
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to update Istio Helm repository (exit code $LASTEXITCODE)."
    }
}

if ($PSCmdlet.ShouldProcess("istio-base ($IstioVersion) in namespace 'istio-system' on context '$Context'", "helm upgrade --install")) {
    helm upgrade --install istio-base istio/base `
        --namespace istio-system `
        --create-namespace `
        --version $IstioVersion `
        --kube-context $Context `
        --wait
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to install/upgrade istio-base (exit code $LASTEXITCODE)."
    }
}

if ($PSCmdlet.ShouldProcess("istiod ($IstioVersion, profile=ambient) in namespace 'istio-system' on context '$Context'", "helm upgrade --install")) {
    helm upgrade --install istiod istio/istiod `
        --namespace istio-system `
        --version $IstioVersion `
        --kube-context $Context `
        --set profile=ambient `
        --wait
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to install/upgrade istiod (exit code $LASTEXITCODE)."
    }
}

if ($PSCmdlet.ShouldProcess("istio-cni ($IstioVersion, profile=ambient) in namespace 'istio-system' on context '$Context'", "helm upgrade --install")) {
    helm upgrade --install istio-cni istio/cni `
        --namespace istio-system `
        --version $IstioVersion `
        --kube-context $Context `
        --set profile=ambient `
        --wait
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to install/upgrade istio-cni (exit code $LASTEXITCODE)."
    }
}

if ($PSCmdlet.ShouldProcess("ztunnel ($IstioVersion) in namespace 'istio-system' on context '$Context'", "helm upgrade --install")) {
    helm upgrade --install ztunnel istio/ztunnel `
        --namespace istio-system `
        --version $IstioVersion `
        --kube-context $Context `
        --wait
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to install/upgrade ztunnel (exit code $LASTEXITCODE)."
    }
}

if ($PSCmdlet.ShouldProcess("namespace/$Namespace on context '$Context'", "Ensure namespace exists and label istio.io/dataplane-mode=ambient")) {
    $existingNs = kubectl --context $Context get namespace $Namespace --ignore-not-found -o name
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to inspect namespace '$Namespace' on context '$Context' (exit code $LASTEXITCODE)."
    }
    if ([string]::IsNullOrWhiteSpace($existingNs)) {
        kubectl --context $Context create namespace $Namespace
        if ($LASTEXITCODE -ne 0) {
            throw "Failed to create namespace '$Namespace' on context '$Context' (exit code $LASTEXITCODE)."
        }
    }

    kubectl --context $Context label namespace $Namespace "istio.io/dataplane-mode=ambient" --overwrite
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to label namespace '$Namespace' with istio.io/dataplane-mode=ambient (exit code $LASTEXITCODE)."
    }
}

$peerAuthYaml = @"
apiVersion: security.istio.io/v1
kind: PeerAuthentication
metadata:
  name: default
  namespace: $Namespace
spec:
  mtls:
    mode: STRICT
"@

if ($PSCmdlet.ShouldProcess("PeerAuthentication/default (STRICT mTLS) in namespace '$Namespace' on context '$Context'", "kubectl apply")) {
    $peerAuthYaml | kubectl --context $Context apply -f -
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to apply STRICT PeerAuthentication in namespace '$Namespace' (exit code $LASTEXITCODE)."
    }
}

Write-Host "Istio Ambient Mesh ($IstioVersion) configuration complete for namespace '$Namespace' on context '$Context'."
