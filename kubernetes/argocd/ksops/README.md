# Argo CD KSOPS integration

This overlay patches the Argo CD ConfigMap and repo-server Deployment to run KSOPS v4.5.1. It assumes Argo CD was installed first and that the `sops-age` Secret already exists in the `argocd` namespace.

Bootstrap the Secret from the operator workstation using the procedure in [docs/secrets.md](../../../docs/secrets.md). The private age identity must never be committed to Git.

The KSOPS image is multi-architecture (including linux/arm64) and embeds SOPS 3.12.2, which supports this repository's hybrid post-quantum age identity.

The init container runs `ksops install --with-kustomize`, then mounts both the matching KSOPS and Kustomize binaries into the repo-server. The age identity is mounted read-only at `/.config/sops/age/keys.txt` and `XDG_CONFIG_HOME` is set to `/.config`. If a future Argo CD upgrade changes the repo-server container name, binary paths, or Kustomize plugin requirements, review this patch before upgrading.
