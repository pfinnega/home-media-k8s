param(
    [string]$AgeKeyFile = "$HOME\.config\sops\age\keys.txt",
    [string]$ArgoCDVersion = 'v3.6.7'
)

$ErrorActionPreference = 'Stop'

if (-not (Test-Path -LiteralPath $AgeKeyFile)) {
    throw "Age private key file not found at $AgeKeyFile"
}

& kubectl config current-context | Out-Null
if ($LASTEXITCODE -ne 0) { throw 'kubectl is not configured. Set KUBECONFIG to the Pi cluster first.' }
& kubectl get nodes
if ($LASTEXITCODE -ne 0) { throw 'Cannot reach the Kubernetes cluster. Check KUBECONFIG and the Pi LAN address.' }

& kubectl create namespace argocd --dry-run=client -o yaml | kubectl apply -f -
if ($LASTEXITCODE -ne 0) { throw 'Could not create or confirm the argocd namespace.' }

$installUrl = "https://raw.githubusercontent.com/argoproj/argo-cd/$ArgoCDVersion/manifests/install.yaml"
& kubectl apply -n argocd -f $installUrl
if ($LASTEXITCODE -ne 0) { throw 'Argo CD installation failed.' }

& kubectl rollout status deployment/argocd-repo-server -n argocd --timeout=10m
if ($LASTEXITCODE -ne 0) { throw 'Argo CD repo-server did not become ready.' }

& kubectl create secret generic sops-age --namespace argocd --from-file="keys.txt=$AgeKeyFile" --dry-run=client -o yaml | kubectl apply -f -
if ($LASTEXITCODE -ne 0) { throw 'Could not provision the SOPS age identity Secret.' }

& kubectl apply -f kubernetes/argocd/root-app.yaml
if ($LASTEXITCODE -ne 0) { throw 'Could not apply the root Argo CD Application.' }

Write-Host 'Argo CD bootstrap submitted. Check the argocd-ksops Application and repo-server rollout before syncing encrypted workloads.'
