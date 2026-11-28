# Nix binary cache

The homelab serves `https://cache.froment.software` through `niks3`, backed by a dedicated MEGA S4 bucket. The module is `services/nix-cache.mod.nix`; the public route is in `hosts/homelab/routes.mod.nix`.

## Decisions

- **niks3 backed by MEGA S4, not nix-serve-ng over the local store.** `nix-serve-ng` served `/nix/store` straight through the homelab internet upload and lost cached paths whenever local garbage collection ran. `niks3` stores compressed NARs in MEGA S4 and tracks references in PostgreSQL for automatic S3 garbage collection.
- **Dedicated S4 bucket and IAM user, separate from Restic.** The cache uses its own bucket (`homelab-nix-cache`) and IAM credentials, isolated from the Restic backup bucket (`homelab-backups`). A cache purge or credential leak cannot touch host backups.
- **Private S4 bucket with read proxy and 307 NAR redirects.** `niks3` serves `nix-cache-info`, `index.html`, `/api/cache-stats`, and `.narinfo` metadata from the private bucket, and answers `nar/*` requests with a 307 redirect to a 15-minute presigned MEGA S4 URL. Clients download heavy NAR files directly from MEGA S4 without saturating the homelab upload link, and the bucket stays private.
- **One public name, `cache.froment.software`.** Every flake, host and CI job names `https://cache.froment.software` with the `homelab-cache-1` key. `cache.homelab.sacha.house` stays as a route alias, so flakes that still name it keep working.
- **CI pushes with GitHub OIDC, no secret.** Workflows of the owners in `services.nixCache.githubActionsOwners` push through `Mic92/niks3-action` with an OIDC token whose audience is `https://cache.froment.software`. Fork pull requests get no token, so they read the cache and push nothing.
- **Priority 41, after `cache.nixos.org` (40).** Nix fetches upstream packages from `cache.nixos.org` first and falls back to `cache.froment.software` for custom builds. This saves MEGA S4 egress quota.
- **Automatic upload via `niks3-auto-upload`.** Every local build on the homelab and on `workhorse` (`nixCacheUploader`), including the self-hosted GitHub Actions runner building all NixOS hosts, pushes its outputs to `niks3` over loopback through `post-build-hook`.
- **Built-in landing page instead of the custom Python dashboard.** `niks3` generates `index.html` and serves live object and closure statistics at `/api/cache-stats`. The old `nix-cache-dashboard` timer and Python server are removed.
- **Consistent PostgreSQL snapshot before Restic.** `/var/lib/postgresql` is persisted under `/persist`, outside Restic's live file paths. `niks3-db-snapshot.service` writes a consistent `pg_dump` to `/data/Backups/niks3` before `restic-backup.service` runs.

## Subtleties

- **Lifecycle rule disabled (`abortIncompleteUploadsDays = 0`).** MEGA S4 does not implement S3 bucket lifecycle configuration APIs; disabling it avoids startup warnings while `niks3 gc` still cleans failed uploads after 6 hours.
- **Path-style S3 addressing (`bucketLookup = "path"`).** Path-style requests work reliably with MEGA S4 endpoints (`s3.eu-paris.megas4.com`) without wildcard TLS issues.
- **Traefik body limit.** `cache.froment.software` sets `maxRequestBodyBytes = 134217728` (128 MiB) to match `niks3`'s closure push request limit.
- **SOPS secret ownership.** `niks3` and `niks3-gc` run as the `niks3` user, so `nix-cache/signing-key`, `nix-cache/api-token`, `nix-cache/s3-access-key`, and `nix-cache/s3-secret-key` are owned by `niks3:niks3` with mode `0400`. `niks3-auto-upload` reads `api-token` via systemd `LoadCredential`.
