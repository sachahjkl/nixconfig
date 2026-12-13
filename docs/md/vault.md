# Emergency vault access

Pin [vault.sacha.house](https://github.com/sachahjkl/vault.sacha.house) with Tack.
The application repository owns the Go server, embedded browser assets and authentication tests.
A single package keeps the browser protocol and server in sync.

The public hostname must work outside the tailnet. Traefik forwards HTTPS requests to the loopback listener.
SOPS owns the Argon2id site password hash in `secrets/homelab.yaml` under `vault-reader/password-hash`.
systemd supplies a read-only credential. A rotation restarts the reader and discards pending challenges.
The reader only writes passkey records to `/data/VaultAuth`. Password rotation does not revoke passkeys.

A separate publisher replaces the encrypted snapshot in volatile storage on each file change.
The web process cannot browse the source directory. The browser unlocks the snapshot locally.
