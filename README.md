# Home Media Kubernetes

Infrastructure-as-Code for a Raspberry Pi 5 (8 GB) single-node K3s media stack, managed by Ansible and Argo CD.

> **Deployment status:** initial repository scaffold. Review the preflight checks and replace site-specific values before running Ansible or syncing Argo CD. No credentials or personal feed URLs belong in Git.

## Target architecture

- Raspberry Pi OS Lite 64-bit on the 256 GB microSD; K3s local application data stays on the SD.
- K3s single node initially; manifests are structured to allow additional nodes later.
- Ansible prepares the Pi, mounts the NAS export and installs K3s.
- Argo CD reconciles Kubernetes resources from this repository.
- Sonarr, Radarr, Prowlarr and qBittorrent are deployed as separate applications; qBittorrent shares a Pod network namespace with Gluetun.
- Plex is a separate Argo CD Application, with its config/metadata on local storage and media mounted read-only from the NAS.
- LAN-only access. No router port forwarding. Use DHCP reservations and router-provided local DNS records where possible.

## Storage layout

The NAS export is mounted at `/mnt/media` (NFSv4.1 by default).

```text
/mnt/media/
├── Audio Visual/
│   ├── TV/
│   ├── TV (inactive)/
│   └── Movies/
└── shared/
    └── downloads/
        ├── incomplete/
        └── complete/
```

All media-processing containers must see the same NAS mount at `/mnt/media`. This avoids remote path mappings. Hardlinks are optional: the deployment must verify NAS filesystem support and must not assume hardlinks work. If unsupported, Sonarr/Radarr can copy completed downloads.

## Repository map

- `ansible/`: host preparation, NFS client and K3s bootstrap.
- `kubernetes/argocd/`: Argo CD bootstrap and root application.
- `kubernetes/storage/`: static NAS PV/PVC.
- `kubernetes/apps/`: application definitions and configuration.
- `config/`: example variables and operator-facing settings.

## First-time setup

1. Review `ansible/inventory/hosts.yml` and `ansible/group_vars/all.yml`.
2. Install Ansible dependencies: `ansible-galaxy install -r ansible/requirements.yml`.
3. Run the preflight playbook before making changes: `ansible-playbook -i ansible/inventory/hosts.yml ansible/site.yml --tags preflight`.
4. Create an age key and configure SOPS. Keep the age **private** key securely backed up; commit only SOPS-encrypted secret manifests.
5. After Argo CD is installed, create the `sops-age` Secret in the `argocd` namespace from the workstation's private key file. The root application installs the KSOPS repo-server integration from `kubernetes/argocd/ksops`; see [docs/secrets.md](docs/secrets.md).
6. Configure Proton VPN WireGuard settings and the ShowRSS URL as SOPS-encrypted Kubernetes Secrets. Never put these values in ordinary YAML, shell history, or GitHub Actions logs.
7. Review the NAS export permissions for UID/GID 1000 and test create/rename/delete as that identity.
8. Bootstrap K3s and Argo CD only after the preflight checks pass.
9. Add router DNS records for the chosen `.home.arpa` hostnames, pointing at the Pi's reserved LAN address.

## Important operational settings

- NAS server: `192.168.1.200`; export: `/nfs/Public`; mount: `/mnt/media`.
- Container UID/GID: `1000:1000`.
- Download paths: `/mnt/media/shared/downloads/incomplete` and `/mnt/media/shared/downloads/complete`.
- qBittorrent seeding: stop when ratio reaches `0.2` **or** seeding time reaches `48h`.
- ShowRSS: RSS enabled; automatic search disabled initially; interactive search enabled.
- Plex TV library contains both TV folders; Movies library uses the Movies folder.
- Monitoring manifests are planned but disabled by default to conserve Pi resources.

## Security notes

- LAN only; do not expose services directly to the internet or configure router port forwarding.
- Gluetun must provide the network namespace for qBittorrent, with its firewall/kill switch enabled. Verify traffic is blocked when the VPN is unavailable.
- Use SOPS + age for VPN credentials, API keys, Plex claim token and the private ShowRSS feed URL.
- Backups should be encrypted before leaving the Pi and stored on the NAS. Store the age recovery key separately from the NAS.
- Pin container/chart versions before production use; avoid `:latest`.

## Known hardware caveat

Plex hardware transcoding on Raspberry Pi 5 is not assumed to work. Start with direct play and validate any hardware-accelerated path independently; software transcoding may be too demanding for this device.

## Documentation

See [config/README.md](config/README.md) and [docs/operations.md](docs/operations.md) for variable ownership and operating procedures.
