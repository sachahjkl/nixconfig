{self, ...}: {
  flake.nixosModules.homelabRoutes = {config, ...}: let
    inventory = import ../../inventory.nix;
    observability = config.services.observabilityStack;
    k3sIngress = {
      upstreamHost = "127.0.0.1";
      upstreamPort = config.services.k3sPlatform.ingressPort;
    };
  in {
    services.reverseProxy = {
      enable = true;
      address = inventory.homelab.lan;
      controlAddress = inventory.homelab.tailnet;
      controlInterface = "ts0";
      cloudflareDnsSopsFile = self + /secrets/shared.yaml;
      dockerNetwork = "services";
      acmeEmail = inventory.email;
      defaultDomainRedirect = "sacha.house";
      dns = {
        aRecords = {
          "bao.sacha.house" = inventory.homelab.tailnet;
          ${config.services.containerRegistry.domain} = config.services.containerRegistry.address;
          "workhorse.sacha.house" = inventory.workhorse.ipv4;
          # The object cache of modus runs on workhorse (hosts/workhorse/workhorse.mod.nix).
          "cache.modus.systems" = inventory.workhorse.ipv4;
          "cache.modus.froment.software" = inventory.workhorse.ipv4;
        };
        # The WAN address of the house changes without a rebuild: the reconciler
        # reads it from the network at each push, and a timer pushes every interval.
        wanARecords = ["homelab.sacha.house"];
        syncInterval = "5min";
        acmeZoneNames = [
          "froment.software"
          "modus.systems"
          "sacha.house"
        ];
        defaultType = "CNAME";
        defaultProxied = false;
        defaultTarget = "homelab.sacha.house";
        cnames = {
          # Cloudflare flattens a CNAME at a zone apex, so the apexes follow the
          # dynamic address of homelab.sacha.house like every other name.
          "froment.software" = "homelab.sacha.house";
          "*.homelab.sacha.house" = "homelab.sacha.house";
          "*.froment.software" = "froment.software";
          "*.sacha.house" = "homelab.sacha.house";
          "sacha.house" = "homelab.sacha.house";
          "www.froment.software" = "froment.software";
          # Tower's site (github.com/sachahjkl/tower): GitHub Pages, not proxied, so GitHub issues its certificate.
          "tower.froment.software" = "sachahjkl.github.io";
          "www.sacha.house" = "sacha.house";
        };
        # The site of modus is served by GitHub Pages behind the Cloudflare proxy.
        proxiedCnames = {
          "modus.systems" = "sachahjkl.github.io";
          "www.modus.systems" = "sachahjkl.github.io";
        };
        zoneNames = [
          "sacha.house"
          "froment.software"
          "modus.systems"
        ];
      };
      hosts = {
        "vault.sacha.house" = {
          upstreamHost = "127.0.0.1";
          upstreamPort = 18764;
          maxRequestBodyBytes = 65536;
          robotsNoIndex = true;
          dns.enable = false;
        };

        ${observability.grafanaDomain} = {
          dockerContainer = "grafana";
          dockerPort = 3000;
        };

        ${observability.otlpDomain} = {
          dockerContainer = "otel-collector";
          dockerPort = 4318;
          basicAuthFile = observability.otlpBasicAuthFile;
          maxRequestBodyBytes = 16777216;
        };

        "secret.homelab.sacha.house" = {
          dockerContainer = "vaultwarden";
          dockerPort = 80;
        };

        "cache.froment.software" = {
          aliases = ["cache.homelab.sacha.house"];
          upstreamHost = "127.0.0.1";
          upstreamPort = 5000;
          maxRequestBodyBytes = 134217728;
        };

        "aubetoile.dev" = {
          dockerContainer = "aubetoile";
          dockerPort = 80;
          dns = {
            enable = false;
          };
        };

        # sae.aubetoile.dev is disabled until its container moves to a newer PHP.

        "dns.sacha.house" = {
          dockerContainer = "pihole";
          dockerPort = 80;
        };

        "debrid.homelab.sacha.house" = {
          dockerContainer = "rdtclient";
          dockerPort = 6500;
        };

        "homelab.sacha.house" = {
          dockerContainer = "Dashy";
          dockerPort = 8080;
          # The A record is the WAN address, managed by dns.wanARecords.
          dns.enable = false;
        };

        "pixels.aubetoile.dev" = {
          dockerContainer = "pixelsaubetoiledev-pixels_web-1";
          dockerPort = 80;
          dns.enable = false;
        };

        "api.pixels.aubetoile.dev" = {
          dockerContainer = "pixelsaubetoiledev-pixels_api-1";
          dockerPort = 8080;
          dns.enable = false;
        };

        "ai.sacha.house" = {
          upstreamHost = "127.0.0.1";
          upstreamPort = 4096;
        };

        "superadmin.sacha.house" = {
          upstreamHost = "127.0.0.1";
          upstreamPort = 18886;
          basicAuthFile = config.sops.secrets."superadmin/htpasswd".path;
          robotsNoIndex = true;
        };

        "router.sacha.house" = {
          scheme = "https";
          upstreamHost = "192.168.50.1";
          upstreamPort = 8443;
        };

        "portainer.homelab.sacha.house" = {
          dockerContainer = "portainer";
          dockerPort = 9000;
        };

        "files.sacha.house" = {
          upstreamHost = "127.0.0.1";
          upstreamPort = 8082;
        };

        "share.sacha.house" = {
          upstreamHost = "127.0.0.1";
          upstreamPort = config.services.ziplinePlatform.port;
          robotsNoIndex = true;
        };

        # Hommage (OGF prototype) on k3s: the in-cluster ingress routes by host name.
        "hommage.sacha.house" = k3sIngress // {robotsNoIndex = true;};
        "vitrine.hommage.sacha.house" = k3sIngress // {robotsNoIndex = true;};
        "api.hommage.sacha.house" = k3sIngress // {robotsNoIndex = true;};

        "ssh.sacha.house" = {
          upstreamHost = "127.0.0.1";
          upstreamPort = config.services.webTerminal.port;
          basicAuthFile = config.sops.secrets."web-terminal/htpasswd".path;
          robotsNoIndex = true;
        };
      };
    };
  };
}
