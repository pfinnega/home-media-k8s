# Encrypted Restic backups

The `media-backup` Argo CD Application is intentionally manual-sync. Its CronJob is suspended until a `restic-password` Secret is provisioned. The job backs up the K3s local-path storage root (application config PVC data) to a Restic repository on the NAS. Restic encrypts all repository content using the password stored in a SOPS-encrypted Kubernetes Secret.

## Bootstrap the Restic password

Install SOPS 3.12.1 or later on Windows (for example, `winget install -e --id SecretsOPerationS.SOPS`) and verify with `sops --version`. Run from the repository root in PowerShell after SOPS and the age recipient are configured. This generates a random 256-bit password, copies it to the clipboard so you can save it in your password manager, creates a temporary Secret manifest outside the repository, encrypts it with SOPS, and moves only the encrypted file into the repository. It does not print the password.

```powershell
$repo = (Get-Location).Path
$bytes = New-Object byte[] 32
$rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
$rng.GetBytes($bytes)
$rng.Dispose()
$password = [Convert]::ToBase64String($bytes)
$secretYaml = @"
apiVersion: v1
kind: Secret
metadata:
  name: restic-password
  namespace: media
type: Opaque
stringData:
  password: "$password"
"@
Set-Clipboard -Value $password
Read-Host 'Save the clipboard password in your password manager, then press Enter'
$tempFile = Join-Path $env:TEMP 'restic-password.yaml'
$encryptedFile = Join-Path $repo 'kubernetes/backup/restic-password.sops.yaml'
try {
    [System.IO.File]::WriteAllText($tempFile, $secretYaml, [System.Text.UTF8Encoding]::new($false))
    sops --encrypt --in-place --filename-override $encryptedFile $tempFile
    if ($LASTEXITCODE -ne 0) { throw 'SOPS encryption failed; no encrypted Secret was created.' }
    Move-Item $tempFile $encryptedFile
} finally {
    if (Test-Path -LiteralPath $tempFile) { Remove-Item -Force $tempFile }
    Remove-Variable password, bytes, secretYaml -ErrorAction SilentlyContinue
}
```

Back up the Restic password securely outside the NAS (for example in a password manager). Losing it makes the Restic repository unrecoverable. Do not commit the plaintext temporary file or place it in the repo.

After creating the encrypted file, edit `kubernetes/backup/kustomization.yaml` and add the generator:

```yaml
generators:
  - restic-password-generator.yaml
```

Commit the encrypted file and Kustomize change. Confirm the Argo CD KSOPS repo-server integration is healthy before syncing `media-backup`. Then manually Sync the `media-backup` Application. The CronJob remains suspended until the next step.

## Enable scheduled backups

After confirming the `restic-password` Secret exists in namespace `media` and the NAS path `/mnt/media/shared/backups` is writable by UID/GID 1000, set `backup_suspended: false` in `ansible/group_vars/all.yml`, render the manifests, review the diff, and commit the updated `kubernetes/backup/cronjob.yaml`. Sync `media-backup` again. The schedule defaults to 03:17 Europe/Dublin and retains 30 daily snapshots.

Run the first backup manually from the CronJob in Kubernetes or Argo CD, then verify the repository contains a snapshot. Do not assume backups are working until a restore test succeeds.

## Scope and consistency

- Backed up: all application config PVC data stored under the K3s local-path root on the microSD.
- Not backed up: the media library and downloads on the NAS (they already reside on the NAS); the Kubernetes SQLite database; the K3s server token; or the age private key.
- Kubernetes manifests and host configuration are version-controlled in this Git repository. Rebuild K3s and Argo CD from Ansible/Git, then restore application PVC data from Restic.
- This is a file-level backup while applications may be running. Enable native scheduled database backups in Sonarr, Radarr and Prowlarr and keep those backup files in their config PVCs. Treat the first restore as a validation step, because file-level backup is not a transactionally consistent database snapshot.

## Restore

1. Install K3s and Argo CD from the repository, provision the NAS media PVC, and restore the same Restic password Secret.
2. Stop the affected application(s) so their config PVCs are not being written.
3. Mount the NAS at `/mnt/media` on a trusted workstation or a temporary recovery Pod and run Restic with the same repository and password.
4. Inspect snapshots with `restic snapshots` and restore the selected snapshot to a temporary directory with `restic restore latest --target <restore-directory>`.
5. Copy the relevant app PVC data back to the local-path storage using the correct UID/GID, then restart the app and validate its database and settings.
6. Keep the original snapshot until the application has been verified.
