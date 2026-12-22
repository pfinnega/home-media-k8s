# Operations and validation

## Before first deployment

- Confirm the Pi has a DHCP reservation and SSH access.
- Confirm the NAS export is reachable from the Pi and exported to the Pi's LAN address.
- Confirm NFSv4.1 mount works and the NAS maps UID/GID 1000 correctly.
- As UID/GID 1000, create, rename and delete a test file under the media and downloads directories.
- Test hardlink support on the same NAS filesystem with a temporary file and remove both test paths. If unsupported, use copy/import behaviour; do not make hardlinks a requirement.
- Confirm the NAS filesystem has enough free space and that downloads and media are on the same filesystem if hardlinks are desired.
- Verify that no router port forwarding is configured.

## VPN / qBittorrent

qBittorrent and Gluetun share one Pod network namespace. Gluetun is a native Kubernetes sidecar init container; its startup probe must pass before qBittorrent starts. Do not expose a second network path for qBittorrent. The Gluetun firewall is the egress kill switch; verify:
1. VPN-connected egress reports the expected VPN endpoint.
2. Stopping Gluetun or breaking the tunnel prevents qBittorrent network egress.
3. The qBittorrent Web UI is reachable only from the LAN.
4. Proton VPN port forwarding is enabled only if supported by the selected server and current Gluetun integration.

On first start, qBittorrent receives a config file binding torrent traffic to the Gluetun tunnel interface and setting incomplete/completed download paths on the NAS plus a global share-limit policy: stop when ratio 0.2 OR seeding time 48 hours is reached. The config is seeded only if no config exists; later Web UI changes persist. Verify qBittorrent 5.3.1 or later is running so `MatchAny` is supported.

## DNS and access

Prefer router local DNS records and DHCP DNS configuration. Use `.home.arpa` names (for example `sonarr.home.arpa`) pointing to the Pi's reserved address. Kubernetes CoreDNS alone does not make these names resolvable by other LAN clients. If the router cannot provide local records, deploy a LAN DNS service and configure DHCP to advertise it.

No internet-facing ingress, public DNS, or router port forwarding is part of this design.

## Backups and recovery

The opt-in Restic CronJob backs up local-path application configuration PVCs to `/mnt/media/shared/backups/restic` with repository encryption and 30 daily snapshots. It is suspended until the `restic-password` SOPS Secret is installed and the NAS backup directory is writable by UID/GID 1000. Enable native database backups in Sonarr/Radarr/Prowlarr and test a restore; the Restic job is file-level and not transactionally consistent. Git holds the cluster manifests; the K3s SQLite datastore and media library are not included. Keep both the Restic password and age private recovery key outside the NAS.

## Kubernetes Secrets

K3s is installed with `--secrets-encryption`, so Kubernetes Secret objects are encrypted at rest in the cluster datastore. SOPS + age protects secrets in Git; KSOPS decrypts them in the Argo CD repo-server. Protect the Windows kubeconfig and age private key as highly privileged credentials.

## Plex

Use local microSD-backed storage for Plex configuration/metadata and mount the NAS media read-only. Configure one TV library with both active and inactive TV folders, and one Movies library. Start with direct play. Validate Raspberry Pi 5 hardware transcoding independently; do not assume it is supported.
