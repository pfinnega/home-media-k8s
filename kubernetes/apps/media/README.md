# Media application configuration

The four applications are deployed by `media-appset.yaml` using the pinned bjw-s-labs `app-template` chart (5.4.0). Shared LinuxServer container identity and timezone values live in `common-values.yaml`; keep them aligned with `ansible/group_vars/all.yml`. App-specific values are in each app directory.

## Storage layout

- All media containers use the same NAS PVC, mounted at `/mnt/media`.
- Sonarr root folder: `/mnt/media/Audio Visual/TV`.
- Radarr root folder: `/mnt/media/Audio Visual/Movies`.
- qBittorrent incomplete downloads: `/mnt/media/shared/downloads/incomplete` (seeded into its first-run config).
- qBittorrent completed downloads: `/mnt/media/shared/downloads/complete` (seeded into its first-run config).
- Sonarr and Radarr must use those same paths when configuring the qBittorrent download client. This avoids remote path mappings and keeps imports on the same filesystem.
- Prowlarr needs only its local configuration PVC.
- qBittorrent and the *arr apps mount the NAS read-write. Plex mounts it read-only.

Check that the NAS export permits create, rename, and delete operations for UID/GID 1000 before enabling the applications. Hardlinks are optional and must be tested on the NAS filesystem; the configuration does not assume they work.

## Protect the private ShowRSS feed

Keep the previously supplied personal ShowRSS feed URL in a SOPS-encrypted manifest under `kubernetes/apps/media/prowlarr/secrets/showrss-feed.sops.yaml`. Use a Kubernetes Secret manifest with `metadata.name: showrss-feed`, `metadata.namespace: media`, and a `stringData.SHOWRSS_FEED_URL` field, then encrypt it with `sops --encrypt --in-place`. Copy `resources/showrss-generator.yaml.example` to `resources/showrss-generator.yaml` and add it to the `generators:` list in `resources/kustomization.yaml`; the Prowlarr ApplicationSet source includes that path and will create the Secret in namespace `media`. Prowlarr does not read this Secret directly because it stores RSS feed definitions in its own application database. Decrypt the file locally when configuring the feed in the Prowlarr UI, and never commit or paste the plaintext URL.

## LAN access

K3s's bundled Traefik ingress is used for the four web interfaces. Configure the router's local DNS to point these names at the Pi's reserved LAN IP:

- `sonarr.home.arpa`
- `radarr.home.arpa`
- `prowlarr.home.arpa`
- `qbittorrent.home.arpa`

These routes are HTTP-only and intended for the trusted LAN. Do not configure router port forwarding. TLS can be added later with an internal CA/cert-manager once DNS and the applications are verified.

## Provision the Proton VPN Secret

The qBittorrent ApplicationSet child is manual-sync until the `proton-vpn` Secret exists. Create a plaintext Secret manifest locally at `kubernetes/apps/media/qbittorrent/secrets/proton-vpn.sops.yaml` with this shape (never commit it before encryption):

```yaml
apiVersion: v1
kind: Secret
metadata:
  name: proton-vpn
  namespace: media
type: Opaque
stringData:
  WIREGUARD_PRIVATE_KEY: REPLACE_WITH_PRIVATE_KEY_FROM_PROTON_WIREGUARD_PROFILE
```

Encrypt it in place with SOPS, then copy `resources/proton-vpn-generator.yaml.example` to `resources/proton-vpn-generator.yaml` and add that generator to `resources/kustomization.yaml`:

```powershell
sops --encrypt --in-place kubernetes/apps/media/qbittorrent/secrets/proton-vpn.sops.yaml
```

Commit only the encrypted Secret and generator changes. Confirm the Argo CD KSOPS repo-server is Healthy, verify the `proton-vpn` Secret is generated in namespace `media`, then manually Sync the `qbittorrent` Application. Do not sync it before the Secret exists. Never send the WireGuard private key in chat or commit it in plaintext.

## qBittorrent VPN safety

qBittorrent and Gluetun share one Pod network namespace. Gluetun is a native Kubernetes sidecar init container; its startup probe must pass the Gluetun health check before Kubernetes starts qBittorrent. If the VPN is unavailable, the qBittorrent container does not start. The Gluetun firewall remains the egress kill switch if the tunnel later drops. Gluetun requires `/dev/net/tun` and `NET_ADMIN`; the manifest mounts the host TUN character device.

The qBittorrent ApplicationSet child is deliberately created without automated sync. Create the `proton-vpn` Secret in namespace `media` from a SOPS-encrypted manifest and verify the Gluetun configuration before manually syncing that child Application. Do not sync qBittorrent while the Secret is absent.

ProtonVPN WireGuard requires `WIREGUARD_PRIVATE_KEY`; the encrypted Secret should contain that key only. The selected server country defaults to Ireland and can be changed in `qbittorrent/values.yaml`. For Proton port forwarding, generate a WireGuard profile with NAT-PMP enabled and validate that the selected server supports it. Port-forward acquisition and updating qBittorrent's listening port are not enabled yet; until implemented and tested, the downloader uses outbound connectivity without assuming an inbound forwarded port.

## Initial application setup

- On first start, an init container seeds qBittorrent's config with the VPN interface binding (`tun0`), the two download paths and global share limits: stop when ratio reaches 0.2 OR seeding time reaches 2,880 minutes (48 hours). Binding qBittorrent to the tunnel interface is an additional leak-prevention layer alongside Gluetun's firewall. The action is Stop/Pause, not remove. The config is seeded only if no config file exists; later changes are preserved in the PVC. Change the initial Web UI credentials immediately. The LinuxServer image may print a temporary password in its logs.
- In Sonarr, set the active TV root folder and add qBittorrent as a download client at `http://qbittorrent.media.svc.cluster.local:8080`.
- In Radarr, set the Movies root folder and add the same qBittorrent service as a download client.
- In Prowlarr, add Sonarr and Radarr applications using their in-cluster URLs and API keys. Add the previously supplied ShowRSS feed as an RSS feed; keep its private feed URL in an encrypted SOPS Secret or enter it directly in the UI without committing it to Git. Enable RSS sync, leave automatic search disabled initially, and use interactive search until sources are verified.
- Sync Prowlarr indexers to Sonarr and Radarr only where relevant. Use only indexers and sources for content you are authorised to access.

## Resource sizing

The Raspberry Pi 5 has 8 GB RAM and runs a single-node cluster. Resource requests/limits should be measured after the first deployment; avoid aggressive memory limits before observing real usage. Monitoring is prepared as an optional later stage and remains disabled by default.

The qBittorrent defaults are held in `resources/configmap.yaml` and copied to the local config PVC only on first start. To reset those defaults, stop the qBittorrent Application, back up and remove its config PVC, then sync it again; deleting the PVC also removes qBittorrent's existing settings and resume state. Prefer changing settings in the Web UI for an existing installation.
