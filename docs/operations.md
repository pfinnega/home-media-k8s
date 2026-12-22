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

qBittorrent must share the Gluetun Pod network namespace. Do not expose a second network path for qBittorrent. Enable Gluetun's firewall/kill switch and verify:
1. VPN-connected egress reports the expected VPN endpoint.
2. Stopping Gluetun or breaking the tunnel prevents qBittorrent network egress.
3. The qBittorrent Web UI is reachable only from the LAN.
4. Proton VPN port forwarding is enabled only if supported by the selected server and current Gluetun integration.

Configure qBittorrent to stop seeding when either ratio 0.2 or 48 hours is reached.

## DNS and access

Prefer router local DNS records and DHCP DNS configuration. Use `.home.arpa` names (for example `sonarr.home.arpa`) pointing to the Pi's reserved address. Kubernetes CoreDNS alone does not make these names resolvable by other LAN clients. If the router cannot provide local records, deploy a LAN DNS service and configure DHCP to advertise it.

No internet-facing ingress, public DNS, or router port forwarding is part of this design.

## Backups and recovery

Back up application configuration/database PVCs and cluster configuration on a schedule. Encrypt archives before writing to the NAS. Keep the age private recovery key outside the NAS and test a restore periodically. Do not treat an encrypted secret file as recoverable unless its matching age private key is available.

## Plex

Use local microSD-backed storage for Plex configuration/metadata and mount the NAS media read-only. Configure one TV library with both active and inactive TV folders, and one Movies library. Start with direct play. Validate Raspberry Pi 5 hardware transcoding independently; do not assume it is supported.
