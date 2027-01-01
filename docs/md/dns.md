# DNS

Cloudflare holds the zones of the house. `modules/cloudflare-dns.mod.nix` makes the records match the NixOS configuration of the homelab.

## Decisions

- **The configuration is the source of truth for every record.** Each name comes from `services.reverseProxy.hosts`, `dns.cnames`, `dns.aRecords` or `dns.wanARecords`. The reconciler creates, updates and deletes only the records that carry its comment. A record that the tool did not create blocks the push instead of being deleted.
- **One inventory holds the addresses.** `inventory.nix` at the root holds the contact address and the address of each machine. A NixOS module cannot read the configuration of another host, so a shared file is the only place where the homelab learns the address of workhorse, and the reverse.
- **The WAN address of the house is read, not written.** The house sits behind a router with a dynamic public address. `dns.wanARecords` names the records that follow it: the reconciler reads the address from `dns.wanAddressUrl` at each push and updates the record when the address differs.
- **Cloudflare flattens the apex CNAMEs.** `sacha.house` and `froment.software` are CNAMEs to `homelab.sacha.house`, which is the single record that follows the WAN. Cloudflare answers an apex CNAME with the address it resolves to, so an apex needs no address of its own.
- **A timer reconciles.** `dns.syncInterval` runs `cloudflare-dns-push` on the homelab. A change of the WAN address reaches the zones within the interval, with no rebuild and no deploy.

## Refused

- **ddclient or another DDNS client.** A second writer fights the reconciler: the next push restores the address that the configuration names, and the two alternate. One tool writes the records.
- **The house address in the configuration.** Each change of the ISP address needed a rebuild and a deploy, and the address appeared in several files.
- **An A record for each name of the house.** One dynamic A record and CNAMEs leave a single place that follows the WAN.

## Subtleties

- **Tower keeps its GitHub Pages origin.** Cloudflare must proxy the CNAME to redirect visitors to `froment.software/tower/`.
  The website sends `X-Froment-Pages: origin` to read public files without a redirect. A DNS-only record skips the rule.

- **A failed read stops the push.** The reconciler fetches the address before it applies a plan. A timeout or an answer that is not an IPv4 address exits non-zero, so no record changes with an unknown address.
- **The IPv4 address of workhorse is declared.** OVH keeps the DHCP lease of the RISE-2 per MAC address, so `inventory.nix` holds the value once and the reconciler writes it as a fixed record.
- **The reconciler and Traefik use different tokens.** The reconciler reads `cloudflare.dns` from `secrets/shared.yaml`; Traefik reads `cloudflare/traefik-dns` for the ACME DNS-01 challenge.
