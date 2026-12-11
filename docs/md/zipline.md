# Zipline file sharing

The homelab serves `https://share.sacha.house` through Zipline v4. The module is `services/zipline.mod.nix`; the public route is in `hosts/homelab/routes.mod.nix`.

## Decisions

- **Zipline v4 instead of Copyparty or Chibisafe.** Copyparty's interface does not fit daily gallery and admin use, and Chibisafe lacks a nixpkgs package. Zipline v4 runs on Fastify, Drizzle, and a Mantine React dashboard, ships in `nixpkgs` with native `libvips` and `ffmpeg` video thumbnails, generates ShareX `.sxcu` configurations from the dashboard, and reuses the PostgreSQL server that already runs on the homelab for `niks3`.
- **Root file route (`FILES_ROUTE = "/"`), `/go` shortener route.** Uploaded files resolve directly at the domain root (`https://share.sacha.house/<name>.png`), shortened URLs live under `/go/<code>`, and `/` redirects to `/dashboard`.
- **Uploads under `/data/Share/zipline`, atomic chunk assembly on the same mount.** `DATASOURCE_LOCAL_DIRECTORY` points to `/data/Share/zipline` (`0750 zipline:zipline`, readable by the owner via the `zipline` group), and `CORE_TEMP_DIRECTORY` points to `/data/Share/zipline/.tmp` so completed uploads move into place with an in-filesystem `rename`.
- **Automatic loopback `SUPERADMIN` bootstrap.** On a fresh database, Zipline exposes `/api/setup` until the first account is claimed. `zipline-setup.service` claims `/api/setup` over loopback immediately after startup using `zipline/admin-password` from SOPS, and `FEATURES_USER_REGISTRATION = "false"` keeps public registration closed.
- **Consistent PostgreSQL dump and clean Restic backups.** `zipline-db-snapshot.service` writes a `pg_dump` custom archive to `/data/Backups/zipline/zipline.dump` before `restic-backup.service` runs. Restic backs up `/data/Share` and `/data/Backups/zipline`, and excludes `/data/Share/zipline/.tmp` and `/data/Share/zipline/.thumbnail*`.

## Subtleties

- **Pinned account IDs (`uid = 982`, `gid = 982`) and `DynamicUser = false`.** Upstream `services.zipline` uses `DynamicUser = true`, `PrivateUsers = true`, and `ProtectSystem = "strict"`. Overriding `DynamicUser` and `PrivateUsers` to `false` with fixed numeric IDs and `ReadWritePaths = [cfg.filesDir]` keeps `/data/Share/zipline` ownership stable across initrd activations.
- **Only core, proxy, and storage variables in the environment.** Zipline locks any dashboard setting overridden by an environment variable as read-only. Keeping cosmetic and naming options out of `services.zipline.settings` leaves them editable in `/dashboard/admin/settings`.
- **Traefik `readTimeout` for large ShareX video uploads.** ShareX uploads a full video in one multipart `POST`; `websecure` sets `respondingTimeouts.readTimeout = "1h"` so residential uploads beyond 60 seconds do not fail.
