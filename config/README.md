# Configuration ownership

Keep each setting in one authoritative place and pass it through templates rather than repeating literals.

| Setting | Source of truth | Notes |
|---|---|---|
| Pi hostname, timezone, SSH user | `ansible/group_vars/all.yml` | Host-specific values |
| NAS server/export/mount | `ansible/group_vars/all.yml` | NAS path is shared by all media workloads |
| UID/GID | `ansible/group_vars/all.yml` | Keep apps aligned at 1000:1000 |
| Media and download paths | `ansible/group_vars/all.yml` | Same mount path inside all relevant containers |
| LAN domain/hostnames | `ansible/group_vars/all.yml` | Router DNS should resolve `.home.arpa` records to the Pi |
| VPN credentials and ShowRSS feed | SOPS-encrypted Kubernetes Secret | Never commit plaintext |
| App image/chart versions | App manifests/values | Pin versions before production |
| qBittorrent seeding policy | qBittorrent app values | Ratio 0.2 or 48 hours, whichever comes first |

The static NFS PV currently repeats the server and export because Kubernetes manifests do not automatically read Ansible variables. Before deployment, generate this manifest from a template or maintain the same values through a single documented render step. Do not silently let the two sources drift.
