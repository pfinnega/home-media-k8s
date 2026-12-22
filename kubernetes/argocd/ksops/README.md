# Argo CD KSOPS bootstrap patch

This directory contains strategic/merge patch files applied by `scripts/bootstrap-argocd.ps1` after the pinned Argo CD install and after the `sops-age` Secret has been created. It is intentionally not an Argo CD Application or a standalone Kustomize overlay: the patches modify the already-installed `argocd-cm` ConfigMap and `argocd-repo-server` Deployment.

The repo-server init container runs `ksops install --with-kustomize`, then mounts both the matching KSOPS and Kustomize binaries. The age identity is mounted read-only at `/.config/sops/age/keys.txt`; `XDG_CONFIG_HOME` and `SOPS_AGE_KEY_FILE` are set accordingly.

After applying the patches, wait for `kubectl rollout status deployment/argocd-repo-server -n argocd` before syncing any SOPS-encrypted resources. Re-run the patch commands after replacing/upgrading the Argo CD repo-server Deployment.
