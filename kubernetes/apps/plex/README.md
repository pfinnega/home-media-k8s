# Plex

Plex is deployed as its own Argo CD `Application`, not as an ApplicationSet member. It uses a local-path PVC for metadata/configuration and the shared NAS claim mounted read-only at `/mnt/media`. The pod uses host networking so clients can reach `http://<PI-LAN-IP>:32400` directly without a router port-forward or an ingress proxy.

Before first start, you may create a short-lived Plex claim token from your Plex account and place it in a SOPS-encrypted Secret named `plex-claim` with key `PLEX_CLAIM`. Save it as `kubernetes/apps/plex/resources/secrets/plex-claim.sops.yaml`, encrypt it with SOPS, copy `resources/plex-claim-generator.yaml.example` to `resources/plex-claim-generator.yaml`, and add that generator to `resources/kustomization.yaml`. The Plex Application includes this Kustomize resource path, and the Helm values load the Secret if present. No claim token is stored in plaintext Git. If you do not provide a token, the official Plex container's headless first-run flow may require an SSH tunnel to `localhost:32400`.

After the first start:

1. Open `http://plex.home.arpa:32400/web` (or `http://<PI-LAN-IP>:32400/web`) from the LAN (or use the SSH tunnel for initial claiming if no token was supplied).
2. Claim the server using your Plex account.
3. Create one TV library with both `/mnt/media/Audio Visual/TV` and `/mnt/media/Audio Visual/TV (inactive)` as folders.
4. Create one Movies library with `/mnt/media/Audio Visual/Movies`.
5. Keep remote access disabled; do not enable router port forwarding.

Hardware transcoding on Raspberry Pi 5 is not assumed. Prefer Direct Play and validate actual codec/container support; software transcoding can be CPU-intensive. Plex Pass does not guarantee hardware transcoding support on this platform.
