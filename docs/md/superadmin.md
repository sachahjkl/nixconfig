# Superadmin

The game uses WebAssembly threads. The tab needs cross-origin isolation before it can load the office.
Serve the same headers and require the same login for the launcher, workers, artwork and game data.
Traefik checks a dedicated bcrypt record. Keep the matching password in SOPS for the owner.
Only the bcrypt record belongs in the runtime secrets on Homelab.

The game has no application backend or server database. An immutable web directory lives in a Nix
profile on Homelab. A deployment replaces the entire directory. This keeps the Wasm module, scripts
and data together and makes a rollback independent of the system generation. The game host never
receives requests for the player's OpenCode server. A browser keeps the player's layout in IndexedDB.

## Access to workhorse

The browser uses HTTPS for both origins. Tailscale Serve terminates TLS on port 9443 of workhorse.
Caddy checks the exact game origin, method and API path on a loopback listener. It rejects all other
origins, including an absent origin. OpenCode still requires the player's password for each request.

OpenCode checks the requesting origin on the API call as well as on the preflight. The reverse proxy
maps the approved game origin to the server's canonical HTTPS origin on the upstream request.
It maps the response back to the game origin. Keep the browser's fetch metadata intact.
Remove cookies on the private API route. Keep the event stream unbuffered. Do not log request paths,
because a query can identify a project. No additional port opens on the public network.

This keeps the game's browser access separate from the general server on port 443. The game can
gain or lose access without restarting OpenCode, interrupting running sessions or changing the
allowed origins of the general endpoint. Native clients still use the server directly.

## Signed downloads

GitHub hosts the public source and CI artifacts. Workhorse sends Nix outputs to the public
cache through its normal post-build hook. Neither service needs the signing keys or game logins.
The public builds do not grant access to the hosted game or an OpenCode server.

Publish signed downloads through Tailscale Serve on port 443. Only the publication directory
belongs in the route. Keep the two signing keys above it, outside the Nix store.
Install the publisher in a separate Nix profile, as for the web build.

A user timer runs the publisher with the system GitHub CLI. The host supplies its credentials
through `modules/gh.mod.nix`. The publisher checks the repository ID, full name, current master
commit and successful push workflow before signing. It can write only to the publication directory and
private temporary storage. A failed or incomplete build leaves the previous channel available.
Clients check the signed metadata before installing a newer build.
