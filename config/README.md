# Configuration ownership

Keep each setting in one authoritative place and pass it through templates rather than repeating literals.

| Setting | Source of truth | Notes |
|---|---|---|
| Pi hostname, timezone, SSH user | `ansible/group_vars/all.yml` | Host-specific values |
| NAS server/export/mount | `ansible/group_vars/all.yml` | NAS PV is rendered from these values by `ansible/render-storage.yml` |
| UID/GID | `ansible/group_vars/all.yml` | Keep apps aligned at 1000:1000 |
| Media and download paths | `ansible/group_vars/all.yml` | Same mount path inside all relevant containers |
| LAN domain/hostnames | `ansible/group_vars/all.yml` | Router DNS should resolve `.home.arpa` records to the Pi |
| VPN credentials and ShowRSS feed | SOPS-encrypted Kubernetes Secret | Never commit plaintext; ArgoCD decryption integration is a separate bootstrap task |
| App image/chart versions | App manifests/values | Pin versions before production |
| qBittorrent seeding policy | qBittorrent app values | Ratio 0.2 or 48 hours, whichever comes first |

Render the NFS PV/PVC after changing NAS values. Render the media Helm values, ApplicationSet, Plex Application, monitoring Application and backup CronJob after changing app, path, host, schedule or chart settings:

```sh
ansible-playbook -i localhost, ansible/render-storage.yml
ansible-playbook -i localhost, ansible/render-app-values.yml
git diff -- kubernetes/
```

Commit the rendered manifest with the variable change so GitOps always has concrete Kubernetes YAML. See `kubernetes/storage/README.md` for storage safety checks, `kubernetes/apps/media/README.md` for media application configuration, `docs/secrets.md` for age/SOPS, and `docs/backups.md` for Restic.
