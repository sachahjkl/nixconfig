# Copyparty file sharing

The homelab serves `https://share.sacha.house` through `copyparty`. The module is `services/copyparty.mod.nix`; the public route is in `hosts/homelab/routes.mod.nix`.

## Decisions

- **Copyparty, not Zipline or Chibisafe.** Zipline runs Next.js with a separate PostgreSQL database (~300 MiB RAM), and Chibisafe lacks a nixpkgs package. Copyparty runs as one Python process with SQLite indexes (~30 MiB RAM), ships in `nixpkgs` with Pillow, HEIF, RAW, and FFmpeg support, and includes a full web media viewer, resumable uploads, WebDAV, and ShareX support.
- **Root volume at `/data/Share/copyparty` with 4-character file keys (`fk: 4`).** Serving `/data/Share/copyparty` at `[/]` produces clean root URLs (`https://share.sacha.house/photo.png?k=abcd`) with no `/sharex/` prefix. Anonymous visitors get `g` permission only: they cannot upload or list directories, and a request without the exact file name and `?k=` key returns `403`.
- **Temporary share links under `/share`.** Authenticated owners (`A` permission) can also create revocable `/share/<id>` links for files or folders, with optional expiry, password protection, or visitor upload access.
- **Clean upload tree, separate service state.** Uploaded files live in `/data/Share/copyparty` (`0750 copyparty:copyparty`), and the owner joins the `copyparty` group to read them from the shell without granting `copyparty` access to `users`-owned directories. Copyparty's salts, sessions, SQLite indexes (`db/`), share database (`shares.db`), and thumbnails (`hist/`) live in `/data/Services/copyparty` (`0700 copyparty:copyparty`), keeping `.hist` metadata out of `/data/Share/copyparty` and protecting `fk-salt.txt` from LAN guest shares.
- **Repeatable `-c` files keep secrets out of `/nix/store`.** The static server configuration lives in the Nix store, and a second `-c` file rendered by `sops.templates` (`0400 copyparty:copyparty`) supplies `[accounts]`.
- **Consistent backups without thumbnail bloat.** Restic backs up `/data/Share` and `/data/Services/copyparty/config` (including `fk-salt.txt`, so existing `?k=` links never break after a restore), skips `/data/Services/copyparty/hist` (regenerable thumbnails) and live SQLite files, and includes consistent online copies of `up2k.db` and `shares.db` from `sqlite-snapshots.service`.

## Subtleties

- **Pinned account IDs (`uid = 983`, `gid = 983`).** Like `traefik`, `openbao`, and `docker-registry`, `copyparty` uses fixed numeric IDs so `/data/Share/copyparty` and `/data/Services/copyparty` ownership never drifts across initrd activations.
- **Traefik `readTimeout` for large ShareX video uploads.** ShareX sends an entire video in a single multipart `POST` rather than chunked `up2k` requests. Traefik's default 60-second `respondingTimeouts.readTimeout` cuts off large uploads over residential links; `websecure` raises `readTimeout` to `1h`.
- **No `MemoryDenyWriteExecute` in the systemd unit.** Copyparty's Pillow, rawpy, and argon2-cffi dependencies load Python CFFI/ctypes extensions that fail when W^X is enforced on the process.
