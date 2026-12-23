# Secrets management: SOPS, age and KSOPS

This repository uses SOPS-encrypted Kubernetes manifests and age public-key encryption. The Windows workstation key is a hybrid post-quantum recipient (`age1pq1...`). Its long public representation (about 1,959 characters) is expected; do not replace it with a classic X25519 key merely to shorten it.

## Compatibility

- age CLI: 1.4.0 on the Windows workstation.
- SOPS: use 3.12.1 or later locally; the documented Windows install pins v3.13.3.
- KSOPS: v4.5.1 in the Argo CD repo-server. Its embedded SOPS dependency is 3.12.2, which supports hybrid post-quantum age identities.
- KSOPS v4.5.1 publishes a multi-architecture image including linux/arm64.

Review these versions before upgrading Argo CD or KSOPS.

## Windows tooling

Install the official SOPS v3.13.3 Windows binary. The WinGet community manifest can lag behind the current release, so download the upstream release asset and verify its published SHA-256 checksum:


```powershell
$SopsVersion = '3.13.3'
$InstallDir = Join-Path $HOME 'bin'
New-Item -ItemType Directory -Force $InstallDir | Out-Null
$SopsPath = Join-Path $InstallDir 'sops.exe'
$SopsUrl = "https://github.com/getsops/sops/releases/download/v$SopsVersion/sops-v$SopsVersion.amd64.exe"
Invoke-WebRequest -Uri $SopsUrl -OutFile $SopsPath
$ExpectedSha256 = 'a4a9a398858fe8b2ef72d9686d930bf7c5cece9be74ad83ac3b53cfdd70e6b1c'
$ActualSha256 = (Get-FileHash -LiteralPath $SopsPath -Algorithm SHA256).Hash.ToLowerInvariant()
if ($ActualSha256 -ne $ExpectedSha256) {
    Remove-Item -Force $SopsPath
    throw 'SOPS checksum verification failed.'
}
$env:Path = "$InstallDir;$env:Path"
sops --version
```

The checksum is published on the [official SOPS v3.13.3 release](https://github.com/getsops/sops/releases/tag/v3.13.3). This command is for Windows x64; use the corresponding official ARM64 asset on Windows ARM. Add `$HOME\bin` to your user PATH if you want `sops` available in future PowerShell sessions.

## Private key on Windows

The private identity is stored at:

```powershell
$AgeKeyFile = "$HOME\.config\sops\age\keys.txt"
```

Never commit this file, paste it into chat, place it in a repository, or store it on the NAS as the only recovery copy. Keep a separate encrypted backup. To print only its public recipient:

```powershell
age-keygen -y $AgeKeyFile
```

## Bootstrap Argo CD

After K3s is installed, configure Windows `kubectl` to reach the Pi through the SSH tunnel described in [docs/bootstrap.md](bootstrap.md). Run `scripts/bootstrap-argocd.ps1` from the repository root. The script installs pinned Argo CD v3.6.7, waits for the repo-server, creates the `sops-age` Secret directly from the local private-key file, and applies the root Application.

The bootstrap script patches `argocd-cm` to enable Kustomize exec plugins and patches the repo-server to install KSOPS v4.5.1 plus its matching Kustomize binary. It mounts the `sops-age` Secret read-only and sets `SOPS_AGE_KEY_FILE`. Check the rollout:

```powershell
kubectl rollout status deployment/argocd-repo-server -n argocd
```

Do not sync applications containing encrypted resources until this rollout is healthy. K3s is configured with `--secrets-encryption`, so Kubernetes Secret objects are encrypted at rest in the cluster datastore. KSOPS uses Kustomize exec plugins, so only trusted Git repositories should be configured as Argo CD sources. The `home-media` AppProject restricts child applications to this Git repository and the two public chart repositories; protect the `main` branch against unreviewed changes.

## Encrypt a Kubernetes Secret

Create a plaintext Kubernetes Secret manifest locally. Do not commit the plaintext file. Use a filename ending in `.sops.yaml` under `kubernetes/`, so the repository's `.sops.yaml` creation rule selects the post-quantum recipient.

Example structure (replace the placeholder locally):

```yaml
apiVersion: v1
kind: Secret
metadata:
  name: proton-vpn
  namespace: media
type: Opaque
stringData:
  WIREGUARD_PRIVATE_KEY: REPLACE_LOCALLY
```

Save as `kubernetes/apps/media/qbittorrent/resources/secrets/proton-vpn.sops.yaml`, then encrypt in place:

```powershell
sops --encrypt --in-place kubernetes/apps/media/qbittorrent/resources/secrets/proton-vpn.sops.yaml
```

Only commit the encrypted file. `.gitignore` permits `*.sops.yaml` files while ignoring ordinary YAML files under secrets directories. Verify local decryption before committing:

```powershell
sops --decrypt kubernetes/apps/media/qbittorrent/resources/secrets/proton-vpn.sops.yaml
```

Treat decrypted output as sensitive; do not redirect it to a tracked file or paste it into logs or chat.

## KSOPS generator

Each Kustomize application consuming encrypted manifests must include a KSOPS generator, for example:

```yaml
apiVersion: viaduct.ai/v1
kind: ksops
metadata:
  name: media-secrets
  annotations:
    config.kubernetes.io/function: |
      exec:
        path: ksops
files:
  - ./secrets/proton-vpn.sops.yaml
```

Add the generator manifest to the relevant Kustomize `generators:` list. Do not place plaintext Secret manifests in Git.

## Recovery and rotation

- Losing the age private key means encrypted Git history cannot be decrypted.
- Keep an encrypted recovery copy outside the NAS.
- Do not replace the current key until every encrypted file has been re-encrypted and every consumer has the replacement key.
- If compromise is suspected, create a replacement key, update the recipient, re-encrypt secrets, deploy the replacement identity to Argo CD, and remove the old identity only after validating the migration.

## Current deployment boundary

The KSOPS integration is applied by the pinned bootstrap script and is not active until Argo CD is installed, the `sops-age` Secret is created, and the repo-server rollout succeeds. Re-run the KSOPS patch portion of the bootstrap procedure after an Argo CD upgrade if the repo-server Deployment is replaced. No private key is stored in this repository.

## Proton VPN configuration

Non-secret connection settings are centrally configurable in `ansible/group_vars/all.yml`:

- `proton_vpn_service_provider` (default: `protonvpn`)
- `proton_vpn_type` (default: `wireguard`)
- `proton_vpn_server_country` (default: `Netherlands`)
- `proton_vpn_secret_name` (default: `proton-vpn`)
- `proton_vpn_wireguard_private_key_secret_key` (default: `WIREGUARD_PRIVATE_KEY`)

The Gluetun Helm values render these settings from Ansible. The WireGuard private key itself is not a plaintext Ansible variable: it is read from the named Kubernetes Secret using `secretKeyRef`. Keep the actual key only in the local Secret manifest before SOPS encryption; never commit or share the plaintext key. Proton WireGuard mode does not require the Proton account password in this deployment.

