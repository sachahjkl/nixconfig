# Workhorse

`workhorse` is the dedicated OVH RISE-2 server (Intel Xeon E-2388G, 64 GB DDR4 ECC, 2x 512 GB NVMe, 1 Gbps unmetered, Gravelines) used for remote development, OpenCode sessions, and Nix builds. The host configuration lives in `hosts/workhorse/`.

## Decisions

- **Btrfs RAID0 data and RAID1 metadata across both 512 GB NVMe drives.** Each drive allocates a 16 GB swap partition (32 GB striped NVMe swap, since Linux forbids swapfiles on multi-device Btrfs) and gives the rest to a Btrfs array (~920 GB usable) for `/nix`, `/persist`, `/tmp/disk`, and `~/Projects`. Source code lives in Git, build outputs upload to MEGA S4 via `niks3`, and persistent state is backed up daily to MEGA S4 via Restic.
- **Tailscale-only services, hardened public interface.** The public OVH interface allows only key-only SSH (with fail2ban) and Tailscale UDP. Avahi is disabled so mDNS never binds the public interface. `opencode.server` listens on port 4096 (blocked on the public interface, reachable on `ts0`) and `workhorse-tailscale-serve` publishes it over Tailnet HTTPS.
- **User-level Tailscale identity (`tailscale/user-authkey`).** `workhorse` replaces `house-desktop` as the primary development machine and must reach `homelab`, `windows-vm`, and private tailnet services with user-level ACLs, not a restricted server tag.
- **Automatic Nix cache upload (`nixCacheUploader`).** Every local build on `workhorse` uploads to `https://cache.froment.software` (MEGA S4) via `niks3-auto-upload`, authenticated with the cross-host `nix-cache/api-token` in `secrets/shared.yaml`.
- **Full build and virtualization stack.** Docker and Podman (`containerHost`), KVM/QEMU (`kvm-intel`, `qemu_kvm`), `rex.server`, and the `ai` module (`opencode`, `claudeCode`, `antigravity`, `hex`, `herdr`, `omp`, `skills`) are enabled.
- **The object cache of modus runs here.** `services.modusCache` (`modustool cache-serve`) serves QUIC and TCP on port 5010 from the public address, and `cache.modus.systems` points to workhorse. Its data is on the NVMe array (`/persist/var/lib/modus-cache`) and in the daily Restic backup. The homelab served it before; workhorse has the faster link and does not share it with the house.
- **Caddy for public HTTPS, on the public addresses only.** Caddy serves the page of the object cache (`cache.modus.systems`, `cache.modus.froment.software`) with ACME certificates. It binds `141.94.218.228` and the public IPv6 address, because Tailscale Serve already holds port 443 of the tailnet address.
- **Agent secrets in OpenBao, not in a keyring.** A server has no desktop keyring. The secrets plugin of OpenCode uses its OpenBao backend there: KV v2 under `secret/opencode/` on `https://bao.sacha.house:8200`, through the AppRole `opencode-workhorse` (policy of the same name). Its role ID and secret ID are SOPS secrets owned by the user of the OpenCode service. The workstations keep the keyring backend (`secret-tool` from libsecret).
- **Dedicated Restic backup bucket (`workhorse-backups`).** Daily Restic backups protect `/persist/var/lib/sops-nix`, `Projects` (keeping `.git`, excluding build artifacts), OpenCode state and config, `.ssh`, and `.gnupg` using a dedicated MEGA S4 IAM user (`workhorse-restic`) isolated from `homelab-backups` and `homelab-nix-cache`.

## Subtleties

- **UEFI boot, disks by id.** The RISE-2 boots in UEFI. `hosts/workhorse/disko.mod.nix` names both Samsung NVMe drives by `/dev/disk/by-id`. Disko prefixes each partition label with `disk-<disk>-`, so the RAID member of nvme0 is `disk-nvme0-workhorse-btrfs-0`.
- **OVH boot mode and monitoring.** The OVH boot mode is back on the hard disk after installation. OVH monitoring with intervention is off: a rebuild that drops pings must not send the server to rescue.
- **IPv6 is static.** OVH does not announce the IPv6 route. `2001:41d0:306:ae4::1/64` and the on-link gateway `2001:41d0:306:aff:ff:ff:ff:ff` are set in `systemd-networkd`.
- **Remote builder of the workstations.** `modules/workstation.mod.nix` lists `workhorse.sacha.house` as a build machine (speed factor 4, before homelab) with its SSH host key, over the public address, so builds work without Tailscale.
- **Preservation layout.** `/` is tmpfs (25% of RAM = 16 GB). `/persist`, `/nix`, `/tmp/disk`, `/var/lib/docker`, `/var/lib/containers`, `/var/lib/rex`, `/var/lib/tailscale`, and user directories (`Projects`, `.config/opencode`, `.local/share/opencode`, `.ssh`, `.gnupg`, `.config/sops`) live on Btrfs under `/persist`.
- **Migrating from `house-desktop`.** Once `workhorse` is provisioned and joined to Tailscale, sync `~/Projects`, `~/.config/opencode`, and `~/.local/share/opencode` from `house-desktop` with `rsync -aH` over Tailscale.
