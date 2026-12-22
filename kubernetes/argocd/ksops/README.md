# Argo CD KSOPS integration

This overlay patches the Argo CD ConfigMap and repo-server Deployment to run KSOPS v4.5.1. It assumes Argo CD was installed first and that the `sops-age` Secret already exists in the `argocd` namespace.

Bootstrap the Secret from the operator workstation using the procedure in [docs/secrets.md](../../../docs/secrets.md). The private age identity must never be committed to Git.

The KSOPS image is multi-architecture (including linux/arm64) and embeds SOPS 3.12.2, which supports this repository's hybrid post-quantum age identity.

The repo-server uses its bundled Kustomize binary; KSOPS is installed as an exec plugin only. If a future Argo CD upgrade changes the repo-server container name, home directory, or Kustomize plugin requirements, review this patch before upgrading.
