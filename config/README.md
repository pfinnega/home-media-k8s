# Configuration ownership

Keep each setting in one authoritative place and pass it through templates rather than repeating literals.

| Setting | Source of truth | Notes |
|---|---|---|
| Pi hostname, timezone, SSH user | `ansible/group_vars/all.yml` | Host-specific values |
| NAS server/export/mount | `ansible/group_vars/all.yml` | NAS PV is rendered from these values by `ansible/render-storage.yml` |
| UID/GID | `ansible/group_vars/all.yml` | Keep apps aligned at 1000:1000; NFS role tests write/rename/delete and hardlinks, then creates missing directories without changing existing permissions |
| Media and download paths | `ansible/group_vars/all.yml` | Same mount path inside all relevant containers |
| LAN domain/hostnames | `ansible/group_vars/all.yml` | Router DNS should resolve `.home.arpa` records to the Pi; Grafana is optional |
| VPN credentials, ShowRSS feed, Plex claim token, Grafana admin credentials, Restic password | SOPS-encrypted Kubernetes Secret | Argo CD uses KSOPS; K3s Secret encryption at rest is enabled |
| App image/chart versions and config PVC sizes | `ansible/group_vars/all.yml` | Rendered into Helm values and Argo CD Applications |
| qBittorrent paths and seeding policy | `ansible/group_vars/all.yml` | ConfigMap seeds download paths and MatchAny stop limits (0.2 ratio or 48h) on first start |

Render the NFS PV/PVC after changing NAS values. Render the media Helm values, ApplicationSet, Plex Application, monitoring Application and backup CronJob after changing app, path, host, schedule or chart settings:

```sh
ansible-playbook -i localhost, ansible/render-storage.yml
ansible-playbook -i localhost, ansible/render-app-values.yml
git diff -- kubernetes/
```

Commit the rendered manifest with the variable change so GitOps always has concrete Kubernetes YAML. See `kubernetes/storage/README.md` for storage safety checks, `kubernetes/apps/media/README.md` for media application configuration, `docs/secrets.md` for age/SOPS, and `docs/backups.md` for Restic.
