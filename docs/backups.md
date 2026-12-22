# Backups and recovery

Automated backups use Restic. The scheduled job backs up local-path application configuration PVCs from the Pi's microSD to the NAS. Restic encrypts the backup repository before data is written to the NAS.

See [kubernetes/backup/README.md](../kubernetes/backup/README.md) for the password bootstrap, enablement and restore procedure.

## Security

- Restic repository password is stored as a SOPS-encrypted Kubernetes Secret and as a separate secure recovery copy.
- Age private key is not stored on the NAS and must have a separate encrypted recovery backup.
- Kubernetes Secret encryption at rest is enabled in the K3s server configuration.
- No router port forwarding or public backup endpoint is required.

## Coverage

Application config PVCs are backed up. The media library and download data are not copied because they already live on the NAS. The Git repository is the source of truth for Kubernetes and Ansible configuration. The K3s internal database is rebuilt from GitOps rather than restored from this file backup.

File-level backups run while applications may be active. Configure each *arr application's own scheduled database backup and verify a full restore before relying on the backup system.
