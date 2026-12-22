# Cluster and Argo CD bootstrap (Windows)

This procedure assumes the Pi has K3s installed by Ansible and that its SSH user and reserved LAN address have been filled into `ansible/inventory/hosts.yml`. The Argo CD installation is pinned to v3.6.7; update it deliberately rather than using the moving `stable` manifest.

## Ansible controller on Windows

Run Ansible from WSL2 Ubuntu (or another Linux controller), not native PowerShell. If the repository is cloned under your Windows Development folder, WSL sees it at:

```bash
cd /mnt/c/Users/pfinn/Development/Checkouts/home-media-k8s
```

Install Ansible and the required collections in WSL. The Argo CD bootstrap script and `kubectl` SSH-tunnel steps below run in Windows PowerShell.

## 0. Update the Windows checkout

If you have not cloned the repository yet, or want to update the existing checkout under your Development folder:

```powershell
$CheckoutPath = Join-Path $HOME 'Development\Checkouts\home-media-k8s'
if (Test-Path -LiteralPath $CheckoutPath) {
    git -C $CheckoutPath pull --ff-only
} else {
    git clone https://github.com/pfinnega/home-media-k8s.git $CheckoutPath
}
Set-Location $CheckoutPath
```

Resolve any local Git changes before pulling; the command deliberately uses fast-forward-only updates and will not overwrite local work.

## 1. Prepare a local kubectl context

Install a compatible `kubectl` on Windows. Create a local kubeconfig directory, then copy the K3s admin kubeconfig from the Pi. Replace the example SSH user/address with the actual inventory values:

```powershell
New-Item -ItemType Directory -Force "$HOME\.kube" | Out-Null
$kubeConfig = ssh pi@192.168.1.50 'sudo cat /etc/rancher/k3s/k3s.yaml'
[System.IO.File]::WriteAllLines("$HOME\.kube\config", $kubeConfig, [System.Text.UTF8Encoding]::new($false))
$env:KUBECONFIG = "$HOME\.kube\config"
```

The K3s kubeconfig normally points to `https://127.0.0.1:6443`. Keep that address and open an SSH tunnel in a separate PowerShell window:

```powershell
ssh -N -L 6443:127.0.0.1:6443 pi@192.168.1.50
```

Leave the tunnel running. In the first PowerShell window, verify `kubectl get nodes` works. The kubeconfig contains cluster-admin credentials: keep it outside Git, protect it with Windows account encryption, and do not share it.

## 2. Install Argo CD and bootstrap SOPS

From the repository root, run:

```powershell
.\scripts\bootstrap-argocd.ps1
```

The script installs the pinned Argo CD v3.6.7 upstream manifest, waits for the repo-server, creates the `sops-age` Secret from the local private age key file, patches `argocd-cm` and the repo-server to install KSOPS plus its matching Kustomize binary, waits for the patched repo-server rollout, and then applies `kubernetes/argocd/root-app.yaml`. The private key is sent directly to the Kubernetes API and is not written to Git. K3s is configured with Kubernetes Secret encryption at rest.

## 3. Validate and access the Argo CD UI

```powershell
kubectl get applications -n argocd
kubectl rollout status deployment/argocd-repo-server -n argocd
```

Confirm the repo-server rollout is complete before adding or syncing encrypted Secret manifests. To access the Argo CD UI without exposing it on the LAN, retrieve the initial admin password locally and port-forward the service:

```powershell
$encoded = kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}'
[System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($encoded))
kubectl port-forward svc/argocd-server -n argocd 8080:443
```

Open `https://localhost:8080`, sign in as `admin`, and change the initial password. Keep the password in a password manager. The root Application creates the media storage Application, media ApplicationSet, standalone Plex Application, optional monitoring Application and suspended backup Application.

## Notes

- Do not open the Kubernetes API to the whole LAN just to bootstrap Argo CD; the SSH tunnel is sufficient.
- If the Pi's address or SSH account differs from the examples, update the commands before running them.
- The `sops-age` Secret is in namespace `argocd`; K3s encrypts Kubernetes Secrets at rest.
- No Pi or NAS changes are made by the GitHub repository edits alone.
