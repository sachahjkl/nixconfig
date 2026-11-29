_: {
  flake.nixosModules.modusCachePage = {
    config,
    lib,
    options,
    ...
  }: let
    cfg = config.services.modusCachePage;
    hasModusCache = lib.hasAttrByPath ["services" "modusCache" "statusPort"] options;

    # Caddy reads a bare colon in an address as a port, so an IPv6 address takes brackets.
    bindAddress = address:
      if lib.hasInfix ":" address
      then "[${address}]"
      else address;
  in {
    options.services.modusCachePage = {
      enable = lib.mkEnableOption "public HTTPS page of the modus object cache";

      domain = lib.mkOption {
        type = lib.types.str;
        description = "Primary name that serves the page.";
      };

      aliases = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [];
        description = "Additional names that serve the same page.";
      };

      email = lib.mkOption {
        type = lib.types.str;
        description = "Contact address of the ACME account that issues the certificate.";
      };

      bindAddresses = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [];
        description = "Addresses that Caddy binds. An empty list binds every interface.";
      };

      upstreamPort = lib.mkOption {
        type = lib.types.port;
        default =
          if hasModusCache
          then config.services.modusCache.statusPort
          else 5011;
        description = "Loopback port where cache-serve serves its page.";
      };
    };

    config = lib.mkIf cfg.enable {
      services.caddy = {
        enable = true;
        inherit (cfg) email;

        # Without an explicit bind, Caddy takes every address of the machine, and
        # the tailnet address belongs to Tailscale Serve on port 443.
        globalConfig =
          lib.optionalString (cfg.bindAddresses != [])
          "default_bind ${lib.concatStringsSep " " (map bindAddress cfg.bindAddresses)}\n";

        virtualHosts.${cfg.domain} = {
          serverAliases = cfg.aliases;
          extraConfig = ''
            reverse_proxy 127.0.0.1:${toString cfg.upstreamPort}
          '';
        };
      };
    };
  };
}
