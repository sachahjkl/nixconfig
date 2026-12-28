_: {
  flake.nixosModules.superadminSite = {
    services.static-web-server = {
      enable = true;
      listen = "127.0.0.1:18886";
      root = "/nix/var/nix/profiles/superadmin-web";
      configuration = {
        general = {
          directory-listing = false;
          disable-symlinks = true;
          cache-control-headers = false;
        };
        advanced.headers = [
          {
            source = "/**";
            headers = {
              Cache-Control = "private, no-cache";
              Cross-Origin-Opener-Policy = "same-origin";
              Cross-Origin-Embedder-Policy = "require-corp";
              Cross-Origin-Resource-Policy = "same-origin";
              Content-Security-Policy = "default-src 'self'; base-uri 'none'; script-src 'self' 'wasm-unsafe-eval'; worker-src 'self' blob:; style-src 'self' 'unsafe-inline'; connect-src 'self' https: http:; object-src 'none'; frame-ancestors 'none'; form-action 'self'";
              Referrer-Policy = "no-referrer";
              X-Content-Type-Options = "nosniff";
            };
          }
        ];
      };
    };
  };
}
