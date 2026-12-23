# First deployment: step-by-step runbook

This runbook takes a fresh Raspberry Pi 5 and NAS through host preparation, K3s installation, Argo CD bootstrap and first application rollout. Follow the steps in order. It is written for a Windows workstation using WSL2 Ubuntu for Ansible and Windows PowerShell for `kubectl` and Argo CD bootstrap.

> **Safety:** GitHub commits do not provision the Pi or NAS. The Ansible deployment changes the Pi, mounts the NAS and installs K3s. Review the inventory and variables before running the mutating playbook. Keep the age private key, kubeconfig and all plaintext credentials out of Git.

## 1. Prepare the workstation

Install or confirm the following:

- Git.
- WSL2 with Ubuntu (or another Linux machine to act as the Ansible controller).
- Windows PowerShell.
- `kubectl` on Windows.
- `ssh` access from WSL and Windows to the Pi.
- On Windows: age CLI 1.4.0 and SOPS 3.13.3 (or the documented compatible versions).

Clone the repository in Windows if it is not already present:

```powershell
$CheckoutPath = Join-Path $HOME 'Development\Checkouts\home-media-k8s'
if (Test-Path -LiteralPath $CheckoutPath) {
    git -C $CheckoutPath pull --ff-only
} else {
    git clone https://github.com/pfinnega/home-media-k8s.git $CheckoutPath
}
```

Open WSL and enter the checkout:

```bash
cd /mnt/c/Users/pfinn/Development/Checkouts/home-media-k8s
```

Install Ansible and the repository's required collections:

```bash
sudo apt update
sudo apt install -y ansible git openssh-client
ansible-galaxy collection install -r ansible/requirements.yml
ansible --version
```

If your Windows username or checkout location differs, adjust the `cd` path accordingly.

## 2. Configure the Raspberry Pi and NAS

Before running Ansible, make sure:

- Raspberry Pi OS Lite 64-bit is installed and the Pi is reachable over SSH.
- The Pi has a fixed DHCP reservation on the router.
- The NAS exports `/nfs/Public` over NFS to the Pi's LAN address.
- The NAS allows UID/GID `1000:1000` to create, rename and delete files in the relevant directories.
- No router port forwarding is configured.

Edit `ansible/inventory/hosts.yml` and set the Pi's reserved address and SSH account:

```yaml
all:
  children:
    media_nodes:
      hosts:
        raspberrypi:
          ansible_host: 192.168.1.50 # your Pi reservation
          ansible_user: pi           # your SSH account
```

Review `ansible/group_vars/all.yml`. The current defaults include:

- NAS server `192.168.1.200`, export `/nfs/Public`, mount `/mnt/media`, NFSv4.1.
- Timezone `Europe/Dublin`.
- Application UID/GID `1000:1000`.
- Media folders under `/mnt/media/Audio Visual/`.
- Downloads under `/mnt/media/shared/downloads/{incomplete,complete}`.
- Proton VPN provider/type and server country (currently Netherlands).
- qBittorrent stop-seeding limits: ratio `0.2` or `48` hours.

Change any values that do not match your environment. Keep secrets out of this file.

Test SSH and Ansible connectivity from WSL:

```bash
ssh pi@192.168.1.50
# Exit the SSH session, then:
ansible -i ansible/inventory/hosts.yml media_nodes -m ping
```

Replace the example address and username with the values you entered in the inventory.

## 3. Render and review Kubernetes configuration

Rendering runs locally; it does not change the Pi or cluster. From the repository root in WSL:

```bash
ansible-playbook -i localhost, ansible/render-storage.yml
ansible-playbook -i localhost, ansible/render-app-values.yml
git diff -- kubernetes/
```

Inspect the generated PV/PVC, Helm values, ApplicationSet, Plex Application, monitoring Application and backup CronJob. Confirm the NAS paths, hostnames, image/chart versions and VPN country. The generated files are committed alongside their Ansible source variables so Argo CD receives concrete YAML.

Run the syntax checks and the non-mutating host preflight:

```bash
ansible-playbook --syntax-check -i ansible/inventory/hosts.yml ansible/site.yml
ansible-playbook -i ansible/inventory/hosts.yml ansible/site.yml --tags preflight
```

The preflight checks the Pi architecture and K3s version assumptions and reports whether the NFS export can be discovered. Resolve connectivity or architecture problems before continuing.

## 4. Prepare the Pi, mount the NAS and install K3s

This is the first mutating stage. The playbook prepares the operating system, mounts the NAS persistently, checks NAS write/rename/delete and hardlink capability as the application identity, creates missing media directories, and installs the pinned K3s release with Secrets encryption at rest.

From WSL:

```bash
ansible-playbook -i ansible/inventory/hosts.yml ansible/site.yml --tags prepare,k3s
```

Wait for the playbook to complete. If the NFS checks fail, fix NAS export permissions or UID/GID mapping before deploying applications.

Verify on the Pi:

```bash
ssh pi@192.168.1.50
findmnt -T /mnt/media
sudo systemctl status k3s --no-pager
sudo kubectl get nodes -o wide
```

The node should report `Ready`. Exit the SSH session.

## 5. Configure Windows kubectl access through SSH

The bootstrap script expects Windows `kubectl` to reach the cluster. K3s' admin kubeconfig normally points to `127.0.0.1:6443`; use an SSH tunnel rather than exposing the Kubernetes API on the LAN.

In a Windows PowerShell window:

```powershell
New-Item -ItemType Directory -Force "$HOME\.kube" | Out-Null
$kubeConfig = ssh pi@192.168.1.50 'sudo cat /etc/rancher/k3s/k3s.yaml'
[System.IO.File]::WriteAllLines("$HOME\.kube\config", $kubeConfig, [System.Text.UTF8Encoding]::new($false))
$env:KUBECONFIG = "$HOME\.kube\config"
```

In a second PowerShell window, start and leave the tunnel running:

```powershell
ssh -N -L 6443:127.0.0.1:6443 pi@192.168.1.50
```

Back in the first window:

```powershell
kubectl get nodes
```

Confirm the Pi is `Ready`. The kubeconfig grants cluster-admin access: protect it, do not commit it, and do not share it. The `KUBECONFIG` environment variable is session-scoped; set it again in any new PowerShell window.

## 6. Prepare SOPS and age secrets

Follow [Secrets management](secrets.md) for the full SOPS/age procedure. Before bootstrapping Argo CD:

1. Confirm the age private identity exists locally at `$HOME\.config\sops\age\keys.txt`.
2. Confirm `sops --version` and `age --version` work in PowerShell.
3. Confirm `sops --decrypt` can decrypt a test encrypted file using that identity.
4. Ensure the encrypted Proton VPN Secret exists at `kubernetes/apps/media/qbittorrent/resources/secrets/proton-vpn.sops.yaml`. It must contain the WireGuard private key in the `WIREGUARD_PRIVATE_KEY` key, encrypted with this repository's configured age recipient.
5. Commit only the encrypted `*.sops.yaml` file. Never commit the plaintext source, private age identity or decrypted output.

If the Proton VPN Secret is not ready, do not sync qBittorrent. The qBittorrent workload is intentionally gated on the VPN Secret and Gluetun tunnel readiness.

## 7. Install Argo CD and configure KSOPS

In Windows PowerShell, from the repository root, with the SSH tunnel still running and `KUBECONFIG` set:

```powershell
.\scripts\bootstrap-argocd.ps1
```

The script:

- Installs the pinned Argo CD v3.6.7 manifests.
- Creates the `sops-age` Secret in the `argocd` namespace from your local age identity.
- Enables Kustomize exec plugins and installs KSOPS v4.5.1 in the Argo CD repo-server.
- Applies the root Argo CD Application.

Wait for the repo-server to be ready:

```powershell
kubectl rollout status deployment/argocd-repo-server -n argocd --timeout=10m
kubectl get applications -n argocd
```

Do not proceed with encrypted workloads until the repo-server rollout is healthy.

The root Application follows the `main` branch and creates the storage, media ApplicationSet, standalone Plex Application and opt-in applications. Allow Argo CD to reconcile the repository, then inspect application health and sync status.

## 8. Sync and verify the applications

Use the Argo CD UI or `kubectl` to inspect Applications:

```powershell
kubectl get applications -n argocd
kubectl get pods -A -o wide
kubectl get pv,pvc -A
```

Suggested rollout order:

1. **Storage:** confirm the NAS PV/PVC is `Bound` before starting media workloads.
2. **Media ApplicationSet:** review the generated Sonarr, Radarr, Prowlarr and qBittorrent Applications. Confirm the encrypted Proton VPN Secret is present and decrypts successfully in Argo CD before enabling qBittorrent sync.
3. **qBittorrent:** sync only after the Secret and Gluetun configuration are ready. Verify the Gluetun sidecar becomes healthy before qBittorrent starts.
4. **Plex:** sync the standalone Plex Application after storage is bound. Plex config/metadata uses local storage; the NAS media mount is read-only.
5. **Optional components:** monitoring is opt-in. Restic backups remain suspended until the encrypted `restic-password` Secret is provisioned and the backup destination is writable.

Check workloads and services:

```powershell
kubectl get pods -A
kubectl get services -A
kubectl get events -A --sort-by=.lastTimestamp
```

Use the service hostnames configured in `ansible/group_vars/all.yml` (for example `sonarr.home.arpa`, `qbittorrent.home.arpa`, and `plex.home.arpa`). Configure matching local DNS records on the router to point at the Pi's reserved LAN address. These names will not resolve on other LAN devices until local DNS is configured.

For Argo CD UI access without exposing it on the LAN, use the local port-forward procedure in [Cluster and Argo CD bootstrap](bootstrap.md).

## 9. Complete application setup and security checks

- Configure Plex TV and Movies libraries using the paths in the project configuration. Start with direct play; Raspberry Pi 5 hardware transcoding is not assumed.
- Configure Sonarr/Radarr root folders to the NAS paths and download client to qBittorrent using the in-cluster service address.
- Configure Prowlarr application connections to Sonarr and Radarr.
- Confirm qBittorrent incomplete and completed download paths are the NAS paths.
- Verify qBittorrent traffic exits through the expected Proton VPN endpoint.
- Break/stop the VPN tunnel in a controlled test and verify qBittorrent has no network egress (kill-switch test).
- Confirm Web UIs are LAN-only and no router port forwarding exists.
- Configure application-native database backups and test recovery.
- Enable Restic only after following [Backups and recovery](backups.md).

Operational checks and further guidance are in [Operations and validation](operations.md).

## 10. Routine updates

For normal repository changes:

1. Edit the authoritative value in `ansible/group_vars/all.yml` or the relevant Kubernetes source manifest.
2. Re-render generated files when Ansible-owned values change.
3. Review `git diff -- kubernetes/` and ensure no plaintext secrets are staged.
4. Commit and push to `main`.
5. Check the [GitHub Actions validation workflow](https://github.com/pfinnega/home-media-k8s/actions).
6. Argo CD reconciles committed changes from Git. For sensitive or risky changes, review the diff and sync manually rather than relying on automated sync.

For a fresh workstation or disaster recovery, restore the age identity securely before attempting to decrypt any SOPS files. Rebuild the Pi from Ansible and bootstrap Argo CD using the same ordered procedure.
