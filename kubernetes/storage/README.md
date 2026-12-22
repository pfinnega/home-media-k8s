# Shared and local storage

The storage ArgoCD Application is registered by `kubernetes/apps` and deploys this directory.

## NAS media volume

The static `nas-media` PV/PVC exposes the NAS export read-write to workloads in the `media` namespace. The PV reclaim policy is `Retain`; pruning or deleting the claim must not be treated as permission to delete NAS data.

The committed manifest is generated from the central values in `ansible/group_vars/all.yml`:

```sh
ansible-playbook -i localhost, ansible/render-storage.yml
git diff -- kubernetes/storage/nas-media-pv-pvc.yaml
```

Run the render step after changing `nfs_server`, `nfs_export`, `nfs_version`, or `shared_storage_class`, and commit the rendered manifest with the variable change. The PV capacity is a Kubernetes matching value, not a quota enforced by NFS; its default is `1Ti` in `ansible/group_vars/all.yml` (`nfs_pv_capacity`).

All media workloads should mount this claim at the same container path, `/mnt/media`. qBittorrent's incomplete and complete download paths and the Sonarr/Radarr library paths must remain on this same mount. Validate NAS ownership and create/rename/delete permissions for UID/GID 1000 before deploying applications.

## Local application configuration

Use the K3s `local-path` StorageClass for per-application configuration and databases on the Pi's microSD-backed local storage. Create separate PVCs per application when its chart is added; do not share one database/config PVC between applications. These claims are node-local and are not a substitute for the encrypted NAS backup plan.

## Before deployment

- Confirm the NAS export is reachable from the Pi and supports NFS 4.1.
- Confirm the export allows the required UID/GID 1000 operations.
- Test hardlink support on the NAS before enabling any hardlink-dependent workflow. Applications must still work by copying if hardlinks are unavailable.
- Check the rendered PV server and export against the actual NAS settings.
- Do not deploy until the inventory placeholder Pi address and NAS settings have been verified.
