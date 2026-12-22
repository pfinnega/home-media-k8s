# Architecture and Argo CD deployment order

## Bootstrap boundary

Ansible prepares the Raspberry Pi OS, mounts the NAS export and installs single-node K3s. K3s is installed with Kubernetes Secret encryption at rest enabled. A Windows workstation connects to the API through an SSH tunnel, installs pinned Argo CD, provisions the `sops-age` Secret from the local private key, and patches the repo-server with KSOPS before applying the root Application.

## GitOps structure

- `home-media-root` watches `kubernetes/apps`.
- `home-media` AppProject restricts child applications to this Git repository and the App Template and Prometheus Helm repositories. It allows only the cluster-scoped resources needed for the static NFS PV, namespaces and optional Prometheus Operator.
- `media-storage` creates the `media` namespace and binds the static `nas-media` NFS PV/PVC.
- `media-apps` ApplicationSet deploys Sonarr, Radarr, Prowlarr and qBittorrent from the pinned App Template chart. Each app has its own local-path config PVC and shared media PVC where required.
- qBittorrent is manual-sync until the Proton VPN Secret is present. Gluetun is a native sidecar; its startup health probe gates qBittorrent startup, the firewall is the egress kill switch, and qBittorrent binds to the Gluetun tunnel interface.
- Plex is a separate standalone Application, uses a local-path config PVC, host networking on port 32400 and a read-only mount of the shared NAS claim.
- Monitoring is opt-in/manual-sync to conserve RAM. Grafana is exposed only through the LAN Traefik ingress.
- Restic backup is opt-in/manual-sync. Its CronJob is suspended until the SOPS-encrypted repository password Secret exists and NAS write permissions have been tested.

## Sync waves

| Wave | Resource | Reason |
|---:|---|---|
| -30 | `home-media` AppProject | Define permitted sources and destinations first |
| -20 | Helm repository Secret and storage Application | Register OCI chart source and begin provisioning shared storage |
| -10 | (reserved for bootstrap dependencies) | KSOPS itself is installed by the bootstrap script before root-app sync |
| 10 | Media ApplicationSet | Create the media application children |
| 20 | Plex Application | Separate Plex lifecycle |
| 30 | Monitoring Application | Optional observability |
| 40 | Backup Application | Optional encrypted backup CronJob |

Application sync waves order resource creation in the root app; they do not guarantee that a child Application has completed its own sync before the next child is created. Workloads tolerate this by waiting on their PVCs. Verify `nas-media` is Bound before troubleshooting media Pods.

## Storage model

- NAS NFS export `/nfs/Public` is mounted by Kubernetes as `nas-media` at `/mnt/media` inside media Pods.
- Sonarr, Radarr and qBittorrent mount the same NFS claim at the same path to avoid remote path mappings.
- Plex mounts the same claim read-only.
- App config PVCs use K3s `local-path` on the Pi microSD.
- Restic backs up the local-path storage root to an encrypted repository on the NAS; the media library itself is not duplicated by this job.
