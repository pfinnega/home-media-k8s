# Secrets: age + SOPS

No real credentials or personal feed URLs belong in plaintext Git. The repository's `.sops.yaml` currently contains a deliberate placeholder recipient; encryption is **not ready** until it is replaced with the user's age public recipient.

## 1. Create and protect an age key

On a trusted workstation (not the Pi), install `age` and `sops`, then create a key:

```sh
umask 077
age-keygen -o age.key
age-keygen -y age.key
```

The second command prints the public recipient (starts with `age1`). Store the private `age.key` securely offline or in a password manager with recovery access. Do not put it in this repository, on the NAS backup destination alone, or in a container image. The public recipient is safe to commit.

Replace the placeholder recipient in `.sops.yaml` with that public recipient. Keep the private key separately backed up; losing it means encrypted Git secrets cannot be recovered.

## 2. Create and encrypt a Kubernetes Secret locally

Create a temporary plaintext Kubernetes Secret manifest on the trusted workstation. Include only required values, such as Proton VPN WireGuard settings and the ShowRSS feed URL. Do not paste plaintext into GitHub, a pull request, issue, or chat.

Example workflow (replace the local filename and namespace as appropriate):

```sh
export SOPS_AGE_KEY_FILE="$PWD/age.key"
sops --encrypt --in-place kubernetes/secrets/media-credentials.sops.yaml
```

Inspect the result and confirm secret values are encrypted before committing. The encrypted file should retain a `.sops.yaml` suffix so the repository creation rule matches it. Ensure temporary plaintext files are excluded from Git and securely removed after encryption.

## 3. ArgoCD decryption is a required bootstrap step

SOPS encryption at rest does not make ArgoCD decrypt files automatically. Before adding encrypted Secret manifests to an ArgoCD-synchronised Kustomize path, install and configure a supported repo-server decryption integration (for example KSOPS) and provide the age private key to that integration through a controlled bootstrap procedure.

That integration is intentionally **not configured yet**. Do not place encrypted Secret manifests under an automatically synced path until the repo-server can decrypt them and a test proves that plaintext is not exposed in Git or logs. The age private key must never be committed.

## 4. Secret rotation and recovery

- Rotate credentials at their issuing service, then re-encrypt and commit the updated Secret.
- Restrict access to the age private key and keep a tested recovery copy separate from the NAS.
- Back up encrypted Git state and application configuration; do not assume encrypted files alone contain all app state.
- Treat rendered Kubernetes Secret objects and repo-server temporary files as sensitive.
- Never print decrypted manifests or secret values in CI logs.

## Current status

- SOPS creation rule: present, but recipient is still a placeholder.
- age keypair: not created or supplied.
- ArgoCD repo-server decryption: not installed/configured.
- Encrypted application secrets: none committed.

These are deliberate gates, not deployment-ready secrets automation.
