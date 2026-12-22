# Plex

Plex is deployed as its own Argo CD `Application`, not as an ApplicationSet member. It uses a local-path PVC for metadata/configuration and the shared NAS claim mounted read-only at `/mnt/media`. The pod uses host networking so clients can reach `http://<PI-LAN-IP>:32400` directly without a router port-forward or an ingress proxy.

After the first start:

1. Open `http://<PI-LAN-IP>:32400/web` from the LAN.
2. Claim the server using your Plex account. No claim token is stored in Git.
3. Create one TV library with both `/mnt/media/Audio Visual/TV` and `/mnt/media/Audio Visual/TV (inactive)` as folders.
4. Create one Movies library with `/mnt/media/Audio Visual/Movies`.
5. Keep remote access disabled; do not enable router port forwarding.

Hardware transcoding on Raspberry Pi 5 is not assumed. Prefer Direct Play and validate actual codec/container support; software transcoding can be CPU-intensive. Plex Pass does not guarantee hardware transcoding support on this platform.
