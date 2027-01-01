# Intent

This folder records the intent of this configuration: the purpose, the design decisions, the refused alternatives and the subtle points. Documentation for a reader who operates the machines stays in `README.md` and `docs/`.

## Overview

- **Shared services.** Hosts select named modules. Keep each service's NixOS
  and Darwin implementations together in `modules/`. Both platforms use
  the same Syncthing peer list, folder definition and network settings;
  systemd and launchd handle startup separately. Tailscale shares its
  enablement while each desktop uses its own menu implementation.

- **sacha-neo.** Keep the Apple Silicon Mac in `darwinConfigurations` so the
  Linux package and deployment outputs stay Linux-only. Determinate manages
  Nix; nix-darwin manages Git, Tailscale and the existing macOS account.
  Use Touch ID for local sudo prompts. Require approval for each new sudo
  session because a system built from the user's checkout runs code as root.
  Use Cloudflare's public resolvers on Wi-Fi. Both answered consistently
  on the local network where Quad9 refused queries or timed out.
  Accept SSH logins for sacha with the shared admin keys from Tailscale
  address ranges. Keep the Mac's outgoing key separate from the admin list.
  Install Brave Origin and KeePassXC from the pinned Nixpkgs. Brave resets
  its Sparkle preferences on launch. Provide a user profile that enforces
  the two updater settings for Finder, Dock and link launches alike.
  Leave component and extension updates enabled. Run Syncthing
  as the logged-in user, with a loopback GUI and direct Tailscale connections.
  Pair only with homelab for the personal KeePassXC folder. Do not share
  ProjectSecrets with the Mac. SOPS uses the user's age key outside the store.
  Use the native Rex app for tools that honor `TERMINAL`, keeping Ghostty
  available. The upstream Nix package supplies the CLI and terminfo only;
  pin the signed app separately and let it manage the local server.
  Link the system's Rex entry into `~/.terminfo/78`. Apple's interactive
  zsh looks up the terminal before nix-darwin sets `TERMINFO_DIRS`.
  The menu bar controls the existing
  Tailscale daemon through its CLI so the Mac keeps one network identity.
  Use the laptop's SOPS-managed `far-from-home` identity for SSH to inventory
  hosts. Keep the Mac's Ed25519 key local and the shared admin list unchanged.
  Skip standard window transitions so new windows respond immediately.
  Use the scale effect because the Dock requires a minimize effect.
  Let macOS manage windows, Spaces and the menu bar. Separate overlays
  did not track native window decorations reliably.
  Use AnyDrag for Option-drag without changing the window layout. Start
  the installed app so Accessibility points to a stable location.
  Keep three-finger swipes for Spaces. Give AltTab exclusive use of
  horizontal four-finger swipes. Show window thumbnails during the gesture
  and focus the selected window only when the fingers lift.
  Start Stats and KeePassXC at login. Leave Auto-Type permissions, entry
  matching and Tuta sign-in to the user.
  Use the signed KeePassium bundle for macOS Password AutoFill. Keep
  KeePassXC for Brave Origin because Safari's AutoFill popup does not
  cover Brave. Both apps can use the same local KDBX file. Leave file
  selection, unlocking and AutoFill approval to the user.
  Pin the Horizon launcher for Apple Silicon. Let it manage game versions
  and prepare resources from the user's Minecraft Java Edition account.
  Keep worlds and account data outside the Nix store.
  Keep Prism Launcher alongside Horizon for Java Edition instances.
  Use the upstream macOS bundles of Prism and Moonlight to preserve their
  signatures. Moonlight connects to Sunshine on house-desktop. Keep Sunshine
  on demand and persist its identity and paired clients across reboots.
  Start Switchblade with a user launch agent so its shortcut works after
  login. Leave shortcut selection to the user. Keep the app's own login
  item off to avoid two launch requests.
  Install the signed Apple Silicon releases of Hex, OpenCode, Switchblade and Stremio
  through Nix. Keep Stremio's disk image intact in the store. Copy the app
  into the user's Applications folder with ditto because the store drops
  the extended attributes that hold signatures for scripts and media.
  Expose the CLI bundled with OpenCode Desktop to keep both clients on the
  same release. Leave local accounts, permissions and session data in place.
  Reuse the laptop's OpenCode instructions, skills and initial CLI preferences.
  Keep the Mac's permission policy and local configuration. Load session mail
  and its terminal inbox from the pinned plugin sources. The Linux keyring
  backend and the ProjectSecrets plugin do not belong on this Mac.
  Start Fish for interactive login terminals. Keep zsh as the macOS login
  shell so scripts and remote commands keep their existing shell semantics.
  An interactive shell can inherit the nix-darwin initialization flag with
  a shortened PATH. Restore the system bin directory before loading fzf,
  which looks up its own executable even when invoked by absolute path.
  Share the laptop's Vi bindings, aliases and Carapace completions. Use
  Starship for interactive Fish prompts. Keep Fastfetch available on demand
  with the native macOS logo.

- **Ivoire Songbook.** The application repository owns the Nomad job, volume and
  Traefik route. Allow its GitHub identity on `main` only for production. Other
  repositories still use `master`. Keep the email token in SOPS and provision it
  to the job's Nomad variable, outside the image and the host's runtime secrets.

- The Classeur service can own open windows. Keep it running across system
  updates so that changing the executable does not close those windows.

- Both personal computers use Paravent with the same Froment applications.
  Install Tower with the system so both computers get the same release through tack.
  The greeter runs outside the user session. Give it the same cursor package,
  theme and logical size so the pointer stays consistent across login.
  The laptop uses the packaged desktop because it has no source checkout.
  Ardoise handles terminal launches on the laptop. Enabling Ghostty as a
  second terminal also starts its background process at every login.
  Its built-in screen sets the login screen and desktop scale. The greeter
  starts with Num Lock off so the embedded keypad cannot change password input.
  Hyprland stays available in the session menu. In Hyprland, route Print Screen to Cliché's
  registered shortcuts so that Satty cannot open a second capture.

- Paravent's notification panel needs to activate an older item, even after its
  banner expires. The Hokum patch keeps the action alive under the original
  sender and call serial. Only the daemon can send the signal clients trust.

- Keep Stremio on house-desktop rather than every workstation. Its Linux client
  stores its data under the XDG data directory, outside the persistent home folders.

- Enable Heroic only on house-desktop. Preserve its settings and store data
  under `.config/heroic`. The Windows apps module already preserves `Games`,
  which contains Heroic's default game library and Wine prefixes.

- Preserve Sober's data under `.var/app/org.vinegarhq.Sober` only on house-desktop.
  The user installs Sober with `flatpak --user`. The existing persistence for
  `.local/share/flatpak` keeps the installation.

- On house-desktop, Rex starts before the graphical session and its shells can outlive it.
  The graphical session gives local interactive Fish shells its display settings through a private runtime file.

- Steam draws at the highest configured output density. Give the same density to Satellite for
  the steam class. Wayland then scales that buffer for each output. Use ShojiWM's external
  Satellite path to install the cached fork without rebuilding the compositor.

- When Classeur handles folders, it also owns FileManager1. A MIME association alone cannot route a
  browser's request to select a download. Give the terminal an explicit local folder in Thunar.

- `flake.nix` imports every `*.mod.nix` file in the repository as a flake-parts module. A plain NixOS module must be exported through `flake.nixosModules.<name>`.
- `modules/` holds the reusable NixOS modules and the aggregate modules (`common`, `workstation`, `desktop`, `server`, ...).
- `hosts/<host>/` holds the thin host entrypoints, their hardware modules and their disko configurations.
- `services/` holds the homelab and WSL service modules. `packages/` holds wrapped packages, dev shells and the formatter.
- `.tack/` holds the inputs: `pins.toml` declares them, `pins.lock.json` locks them.
- `secrets/` holds SOPS-encrypted YAML. `.sops.yaml` gives the age recipients. sops-nix decrypts them at activation.
- `modules/deploy.mod.nix` deploys the homelab with deploy-rs.

## Subtleties

- **Project databases.** Share only ProjectSecrets between house-desktop, workhorse and homelab. Never add workhorse to the personal KeePassXC folder. Use a separate folder ID and keep versions under /data/Secrets on homelab. The desktop and workhorse can sync directly during a homelab outage. The project dialog uses the virtual desktop on workhorse. Keep the existing keyring and OpenBao plugin for shell commands.

- **Workstation keyring.** Brave Origin depends on the existing GNOME Keyring profile key. Keep it as the sole Secret Service provider. Start KeePassXC in the tray for browser access. Closing the window hides it without changing its lock policy. The YubiKey SSH setup remains independent.

- **Android pairing.** House-desktop and homelab keep their direct links to the Pixel at its Tailscale address. The phone can still sync with either replica when the other is offline.

- **KeePassXC replicas.** House-desktop, house-laptop and homelab share the personal folder over Tailscale. Each keeps its own Syncthing identity in persistent local state. The workstation option starts the tray and syncs the encrypted databases under Documents. House-laptop shares only this folder. If the option is off on house-desktop, remove the personal folder from the local Syncthing configuration before startup. Keep its local files and other shares, because Syncthing still runs for ProjectSecrets. Restic covers the server folder through its parent. Retain remote file versions because deletion propagates before the next backup. Keep conflict copies because Syncthing cannot merge database entries.
- **Browser access.** KeePassXC's Brave checkbox targets `Brave-Browser`.
  Brave Origin reads `Brave-Origin/NativeMessagingHosts` on both systems.
  Link the package manifest there so updates keep the proxy path valid.
  Seed browser integration only on first use. Pairing belongs to the user.

- **Bitwarden CLI on workstations.** The CLI works without a desktop window. Keep personal and work accounts in separate data directories. Browser automation uses its own site-specific secrets.
  The user selects one login by ID in a terminal. Require the exact HTTPS origin on the item to prevent a work SSO password from reaching a relying site. Copy only the username and password. Repeat the import after a password change.

- **tack, not flake.lock.** The inputs are tack pins in `.tack/`. Update them with `nix run .#update` or `tack update <pin>`. Do not rely on `flake.lock`.
  The lock names patched sources by store path. CI builds `.tack`'s `_patched` output before evaluating the flake.
  Keep the output link outside the checkout so the flake cannot include it.
- **OpenCode release floor.** Use the official binary when `llm-agents` lags behind the required stable release. Keep its packaging and use its source again once it reaches that release.
- **MT7927 Bluetooth on Linux 7.4.** Follow the kernel's split `btusb_main.c` layout when building the external module. Keep the module name `btusb` so the existing device bindings still apply.
- **`path:` flake references.** Use `path:$PWD` with `--no-write-lock-file` during development. A `git+file` reference ignores untracked files, so a new module is invisible to the evaluation.
- **deploy-rs for the homelab.** `nix run .#deploy` pushes the homelab configuration over ssh as the `deploy` user, then activates it as root. The flake checks include the deploy-rs checks. A local `nixos-rebuild` on the homelab also works.
- **`/var/lib/nixos` is mounted in the initrd.** Since NixOS 26.11 the activation runs in the initrd. It reads the uid and gid maps there; if they are absent, it gives new ids to the dynamic accounts and groups, and the files on disk keep the old ones. A `switch` then writes the new ids into the maps. To repair a host, install the fix with a boot activation and reboot, before any `switch`.
- **Temporary files on house-desktop.** Builds need more space than the root tmpfs provides. Deleting the previous boot's files held up login for over six minutes. Before mounting `/tmp`, move its old directory aside on the same disk and create an empty one. Keep old directories under a root-only parent. The regular systemd cleanup timer can then remove them, even after several short boots. A live configuration change must leave the mounted directory alone.
- **The Rex server runs as the owner (`sacha`), not as the `rex` account.** The server runs each terminal as its own account. As the `rex` system account, a terminal has no home, no dotfiles and no sudo. As the owner, a terminal is the owner's shell. `REX_RUNTIME_DIR=/run/rex` makes this server the owner's personal server, so every rex command and every `ssh://` session reach it, and it survives logouts without linger. `/var/lib/rex` is preserved so sessions survive a reboot.
- **Display settings for Rex on house-desktop.** A user service writes the display variables as data and systemd removes the file at logout. ShojiWM can publish Xwayland after Wayland, so the service checks for it briefly after writing the first snapshot. Fish reads the file at startup and before commands. It keeps explicit display settings and skips shells with SSH markers. An existing Rex shell refreshes the values it imported after each graphical logout or login.

## File Index

Each intent file gets one line here: a link and a short description.

- [moonlight.md](moonlight.md): the lifetime and capture of the streaming display.

- [vault.md](vault.md): emergency access to the encrypted personal database.

- [dns.md](dns.md): the Cloudflare zones of the house and the reconciler that follows the WAN address.
- [nix-cache.md](nix-cache.md): the S3-backed `niks3` Nix binary cache on the homelab using MEGA S4.
- [windows-vm.md](windows-vm.md): the Windows 11 VM on the homelab for Windows builds and tests over ssh.
- [superadmin.md](superadmin.md): public builds, the password-protected game on Homelab, access to OpenCode and signed downloads on workhorse.
- [workhorse.md](workhorse.md): the OVH RISE-2 remote development, OpenCode, and Nix build server.
- [zipline.md](zipline.md): the Zipline v4 file host and ShareX upload target at `share.sacha.house`.
