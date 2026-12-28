{
  self,
  inputs,
  lib,
  ...
}:
lib.systems.nixosSystem "workhorse" {
  module = {
    config,
    pkgs,
    ...
  }: let
    sharedSecretsFile = builtins.path {
      path = self + /secrets/shared.yaml;
      name = "shared-secrets.yaml";
    };
    inventory = import ../../inventory.nix;
    serverOrigin = "https://workhorse.panthera-python.ts.net";
    officeOrigin = "https://superadmin.sacha.house";
    releaseDirectory = "${config.homeDirectory}/.local/state/superadmin-release";
  in {
    imports = [
      self.nixosModules.disko
      self.diskoConfigurations.workhorse
      self.nixosModules.deployUser
      self.nixosModules.server
      self.nixosModules.keepassSync
      self.nixosModules.containerHost
      self.nixosModules.nixCacheUploader
      self.nixosModules.modusCache
      self.nixosModules.modusCachePage
      self.nixosModules.remoteDesktop
      self.nixosModules.brave
      self.nixosModules.resticBackup
      self.nixosModules.workhorse-hardware
    ];

    networking.hostId = "c0de2388";

    networking.firewall.allowedTCPPorts = [80 443];
    # Caddy's certificates and account survive a reboot.
    persist.system.directories = ["/var/lib/caddy"];

    # Never expose mDNS on a public datacenter interface.
    services.avahi.enable = lib.mkForce false;

    extraUserGroups = ["docker" "kvm"];
    programs.nix-ld.enable = true;

    environment.systemPackages = [
      pkgs.qemu_kvm
    ];

    nix.settings = {
      cores = 0;
      max-jobs = "auto";
      system-features = ["nixos-test" "benchmark" "big-parallel" "kvm"];
    };

    ai = {
      enable = true;
      herdr.enable = true;
    };

    rex.server.enable = true;
    # The deploy user took 1000 at installation.
    users.users.${config.userName}.uid = 1001;

    # A desktop of its own for the agents' browser: XFCE on a virtual display from boot, Brave
    # in it with the user's synced profile, and the browse relay that the extension and the
    # browse MCP servers of OpenCode connect to. voxl shows the desktop in a browser on the
    # tailnet, for a login or a captcha that only the user can do.
    remoteDesktop.voxl = {
      enable = true;
      alwaysOn = true;
      size = "1920x1080";
      hostNames = ["workhorse" "workhorse.panthera-python.ts.net"];
    };
    apps.brave = {
      enable = true;
      passwordStore = "basic";
    };
    fonts.enableDefaultPackages = true;

    systemd.services = {
      opencode.environment.KEEPASSXC_DISPLAY = config.remoteDesktop.voxl.display;
      voxl-brave = {
        description = "Brave on the voxl desktop, for the agents";
        wantedBy = ["multi-user.target"];
        bindsTo = ["voxl-display.service"];
        after = ["voxl-desktop.service"];
        environment = {
          DISPLAY = config.remoteDesktop.voxl.display;
          HOME = config.homeDirectory;
        };
        serviceConfig = {
          User = config.userName;
          Group = "users";
          ExecStart = "/run/current-system/sw/bin/brave-origin --no-first-run --no-default-browser-check";
          Restart = "always";
          RestartSec = 5;
        };
      };

      # browse updates itself in ~/.local/bin and exits for the new version: it comes back at once.
      browse-relay = {
        description = "browse relay, for the extension of the agents' Brave and the MCP servers of OpenCode";
        wantedBy = ["multi-user.target"];
        after = ["network.target"];
        unitConfig.ConditionPathExists = "${config.homeDirectory}/.local/bin/browse";
        environment.HOME = config.homeDirectory;
        path = ["/run/current-system/sw"];
        serviceConfig = {
          User = config.userName;
          Group = "users";
          ExecStart = "${config.homeDirectory}/.local/bin/browse serve";
          Restart = "always";
          RestartSec = 2;
        };
      };

      # Keep the existing HTTPS routes when adding the game's tailnet endpoint.
      # A simple service does not block a switch while Tailscale is logged out.
      workhorse-tailscale-serve = {
        description = "Serve OpenCode and Superadmin over Tailscale HTTPS";
        after = ["tailscaled.service" "opencode.service"];
        wants = ["tailscaled.service"];
        wantedBy = ["multi-user.target"];
        path = [pkgs.tailscale];
        serviceConfig = {
          Type = "simple";
          RemainAfterExit = true;
          Restart = "on-failure";
          RestartSec = 30;
        };
        script = ''
          set -euo pipefail
          until tailscale status --peers=false >/dev/null 2>&1; do
            sleep 30
          done
          tailscale serve --bg --https=443 http://127.0.0.1:${toString config.opencode.server.port}
          tailscale serve --bg --https=9443 http://127.0.0.1:18887
          if test -d "${releaseDirectory}/www"; then
            tailscale serve --bg --https=443 --set-path=/superadmin-updates/ "${releaseDirectory}/www"
          fi
        '';
      };
    };

    # The user's OpenCode service: the terminal clients of workhorse attach to it. Tailnet clients reach it
    # at http://workhorse:4096 (ts0 is a trusted interface, and the firewall closes 4096 on the public
    # address) or over HTTPS through Tailscale Serve.
    opencode.server = {
      enable = true;
      service = true;
      hostname = "0.0.0.0";
      port = 4096;
      passwordFile = config.sops.secrets."opencode/server-password".path;
      cors = [serverOrigin];
    };

    # User-level Tailscale auth gives workhorse the same tailnet ACLs as house-desktop.
    network.tailscale.sopsSecretName = "tailscale/user-authkey";

    sharedSops = {
      enable = true;
      defaultSopsFile = self + /secrets/workhorse.yaml;
      ageKeyFile = "/persist/var/lib/sops-nix/key.txt";
      passwordHashSecretName = "shared/password-hash";
      passwordHashSopsFile = sharedSecretsFile;
    };

    sops.secrets = {
      "tailscale/user-authkey".sopsFile = sharedSecretsFile;

      "opencode/server-password" = {
        owner = "root";
        group = "root";
        mode = "0400";
        restartUnits = ["opencode.service"];
      };

      # The AppRole of the secrets plugin of OpenCode in OpenBao (policy opencode-workhorse).
      # The plugin reads these files at each connection, as the user of the OpenCode service.
      "opencode/openbao-role-id" = {
        owner = config.userName;
        group = "users";
        mode = "0400";
      };

      "opencode/openbao-secret-id" = {
        owner = config.userName;
        group = "users";
        mode = "0400";
      };

      "restic/environment" = {
        owner = "root";
        group = "root";
        mode = "0400";
      };

      "restic/password" = {
        owner = "root";
        group = "root";
        mode = "0400";
      };
    };

    services = {
      containerHost = {
        enable = true;
        dockerDataRoot = "/persist/var/lib/docker";
      };

      nixCacheUploader.enable = true;

      # Keep the game's origin and API access separate from the general server on port 443.
      caddy.virtualHosts."http://:18887" = {
        listenAddresses = ["127.0.0.1"];
        logFormat = null;
        extraConfig = ''
          @office {
            header Origin ${officeOrigin}
            path /api/event /api/project /api/session /api/session/* /api/permission/request /api/form /api/agent /api/model /api/debug/location /api/rpc/superadmin/rooms /api/experimental/session/* /api/experimental/blob/* /api/fs/read/*
            method OPTIONS GET POST PATCH DELETE
          }
          handle @office {
            reverse_proxy 127.0.0.1:${toString config.opencode.server.port} {
              header_up Origin ${serverOrigin}
              header_up -Cookie
              header_down -Set-Cookie
              header_down Access-Control-Allow-Origin ${officeOrigin}
            }
          }
          handle {
            respond 403
          }
        '';
      };

      # The object cache of modus: QUIC and TCP on 5010 from anywhere, its page behind Caddy.
      modusCache = {
        enable = true;
        dataDir = "/persist/var/lib/modus-cache";
        port = 5010;
        statusPort = 5011;
        endpoint = "cache.modus.systems:5010";
        # The cache signing key of the publisher of modus: its release workflow
        # uploads the files of each release and the realisation of the test recipe.
        authorizedKeyFiles = ["${inputs.modus}/resources/keys/cache_signing_key.public"];
      };

      # The page of the object cache over public HTTPS, on the public addresses only.
      modusCachePage = {
        enable = true;
        domain = "cache.modus.systems";
        aliases = ["cache.modus.froment.software"];
        inherit (inventory) email;
        bindAddresses = [inventory.workhorse.ipv4 inventory.workhorse.ipv6];
      };

      resticBackup = {
        enable = true;
        environmentFile = config.sops.secrets."restic/environment".path;
        passwordFile = config.sops.secrets."restic/password".path;
        paths = [
          "/persist/var/lib/sops-nix"
          "/persist/var/lib/modus-cache"
          "/persist/home/${config.userName}/Projects"
          "/persist/home/${config.userName}/.config/opencode"
          "/persist/home/${config.userName}/.local/share/opencode"
          "/persist/home/${config.userName}/.ssh"
          "/persist/home/${config.userName}/.gnupg"
        ];
        excludes = [
          "target"
          "node_modules"
          ".direnv"
          ".cache"
          ".cargo"
          ".rustup"
          ".npm"
          ".bun"
          "zig-out"
          "__pycache__"
          "result"
          "tmp"
          ".local/share/Trash"
        ];
      };
    };

    systemd.user = {
      # The publisher needs the owner's GitHub login. Keep signing keys outside the served directory.
      services.superadmin-publisher = {
        description = "Sign and publish Superadmin updates from GitHub Actions";
        unitConfig = {
          ConditionUser = config.userName;
          ConditionFileIsExecutable = "${releaseDirectory}/publisher/bin/admintool";
          ConditionPathIsDirectory = "${releaseDirectory}/www";
        };
        # The system gh wrapper supplies the owner's login to this user unit.
        path = ["/run/current-system/sw"];
        serviceConfig = {
          Type = "oneshot";
          ExecStart = "${releaseDirectory}/publisher/bin/admintool collect ${releaseDirectory} ${releaseDirectory}/www";
          WorkingDirectory = releaseDirectory;
          TimeoutStartSec = "10min";
          UMask = "0077";
          NoNewPrivileges = true;
          PrivateTmp = true;
          PrivateDevices = true;
          ProtectSystem = "strict";
          ProtectHome = "read-only";
          ReadWritePaths = ["${releaseDirectory}/www"];
        };
      };
      timers.superadmin-publisher = {
        description = "Check for complete Superadmin releases";
        wantedBy = ["timers.target"];
        unitConfig.ConditionUser = config.userName;
        timerConfig = {
          OnBootSec = "2min";
          OnUnitInactiveSec = "5min";
          AccuracySec = "15s";
        };
      };
    };

    system.autoUpgrade = {
      enable = true;
      flake = "${config.nixConfigPath}#workhorse";
      dates = "daily";
      randomizedDelaySec = "45min";
    };
  };
}
