{
  self,
  lib,
  ...
}:
lib.systems.nixosSystem "homelab" {
  module = {config, ...}: let
    inventory = import ../../inventory.nix;
  in {
    imports = [
      self.nixosModules.disko
      self.diskoConfigurations.homelab
      self.nixosModules.deployUser
      self.nixosModules.server
      self.nixosModules.opencodeTelegramBot
      self.nixosModules.homelabLayout
      self.nixosModules.containerHost
      self.nixosModules.observabilityStack
      self.nixosModules.homelabShares
      self.nixosModules.resticBackup
      self.nixosModules.sqliteSnapshots
      self.nixosModules.homelabSecrets
      self.nixosModules.reverseProxy
      self.nixosModules.copyparty
      self.nixosModules.filebrowser
      self.nixosModules.webTerminal
      self.nixosModules.githubRunner
      self.nixosModules.nomadPlatform
      self.nixosModules.k3sPlatform
      self.nixosModules.containerRegistry
      self.nixosModules.openbaoPlatform
      self.nixosModules.homelab-hardware
      self.nixosModules.homelabRoutes
      self.nixosModules.nixCache
      self.nixosModules.windowsVm
    ];

    extraUserGroups = ["docker" "copyparty"];
    homeDirectory = "/data/Home/sacha";
    # /tmp is already on the persistent @data-tmp Btrfs subvolume.
    persist.tmpDisk.enable = false;

    ai = {
      enable = true;
      hex.enable = false;
      herdr.enable = true;
    };

    opencode.server = {
      enable = true;
      passwordFile = config.sops.secrets."opencode/server-password".path;
      cors = ["https://ai.sacha.house"];
    };

    services.opencodeTelegramBot = {
      enable = true;
      telegramTokenFile = config.sops.secrets."opencode-telegram/bot-token".path;
      allowedUserId = "1532149944";
      opencodePasswordFile = config.sops.secrets."opencode/server-password".path;
    };

    homelab.sops.enable = true;
    rex.server.enable = true;

    services = {
      containerHost = {
        enable = true;
        dockerDataRoot = "/data/Docker/storage";
      };

      observabilityStack = {
        enable = true;
        dataDir = "/data/Docker/appdata/observability";
        grafanaDomain = "grafana.sacha.house";
        otlpDomain = "otlp.sacha.house";
      };

      managedGithubRunners = {
        enable = true;
        sopsFile = self + /secrets/homelab.yaml;
        repositories.nixconfig = "https://github.com/sachahjkl/nixconfig";
        trustedRepositories = ["nixconfig"];
        labels = ["nixos" "nix" "homelab"];
      };

      hardwareWatchdog.enable = true;

      thermalGuard = {
        enable = true;
        criticalAction = "poweroff";
      };

      copyparty = {
        enable = true;
        domain = "share.sacha.house";
        filesDir = "/data/Share/copyparty";
        stateDir = "/data/Services/copyparty";
        sopsFile = self + /secrets/homelab.yaml;
      };

      filebrowser = {
        enable = true;
        adminPasswordFile = config.sops.secrets."filebrowser/admin-password".path;
        settings = {
          address = "127.0.0.1";
          port = 8082;
          root = "/data";
        };
      };

      webTerminal = {
        enable = true;
        user = "sacha";
      };

      nomadPlatform = {
        enable = true;
        server = true;
        client = true;
        ingress = true;
        dataDir = "/data/Services/nomad";
        datacenter = "homelab";
        sopsFile = self + /secrets/homelab.yaml;
        interface = "ts0";
        namespaces = ["staging" "production" "demo"];
        ghcrPull.enable = true;
        serverAddresses = [inventory.homelab.tailnet];
        address = inventory.homelab.tailnet;
        githubActions = {
          enable = true;
          owners = ["sachahjkl" "petitpecule"];
          audience = "nomad.sacha.house";
        };
      };

      k3sPlatform = {
        enable = true;
        dataDir = "/data/Services/k3s";
        apiAddress = inventory.homelab.tailnet;
        apiInterface = "ts0";
      };

      containerRegistry = {
        enable = true;
        domain = "registry.sacha.house";
        address = inventory.homelab.tailnet;
        interface = "ts0";
        dataDir = "/data/Services/registry";
        acmeEmail = inventory.email;
        cloudflareSopsFile = self + /secrets/shared.yaml;
        credentialsSopsFile = self + /secrets/homelab.yaml;
      };

      # Windows 11 for the Windows builds and tests of trame (docs/md/windows-vm.md).
      windowsVm = {
        enable = true;
        dataDir = "/data/VMs/windows";
        address = inventory.homelab.tailnet;
      };

      nixCache = {
        enable = true;
        sopsFile = self + /secrets/homelab.yaml;
        snapshotDir = "/data/Backups/niks3";
        githubActionsOwners = ["sachahjkl"];
        s3 = {
          endpoint = "s3.eu-paris.megas4.com";
          bucket = "homelab-nix-cache";
          region = "eu-paris";
        };
      };

      openbaoPlatform = {
        enable = true;
        domain = "bao.sacha.house";
        address = inventory.homelab.tailnet;
        interface = "ts0";
        dataDir = "/data/Services/openbao";
        secretDir = "/data/Secrets/openbao";
        snapshotDir = "/data/Backups/openbao";
        acmeEmail = inventory.email;
        sopsFile = self + /secrets/shared.yaml;
      };

      resticBackup = {
        enable = true;
        paths = [
          "/persist/var/lib/sops-nix"
          "/data/Secrets"
          "/data/Backups/niks3"
          "/data/Backups/openbao"
          "/data/Backups/sqlite"
          "/data/Services"
          "/data/Share"
          "/data/Docker/appdata"
          "/data/Docker/data/Secrets"
          "/data/Docker/storage/volumes"
          "/data/Home"
        ];
        excludes = [
          "/data/Services/openbao/raft"
          ".cache"
          ".npm"
          ".bun"
          ".cargo"
          ".rustup"
          "node_modules"
          ".git"
          "tmp"
          ".local/share/Trash"
          "appdata.bak"
          # k3s: images, kubelet state and logs are rebuilt; the server database and volumes stay backed up.
          "/data/Services/k3s/state/agent"
          "/data/Services/k3s/state/data"
          "/data/Services/k3s/kubelet"
          "/data/Services/k3s/pod-logs"
          # Registry images are rebuilt from their repositories.
          "/data/Services/registry"
          # Copyparty thumbnails regenerate on demand; live SQLite files are snapshotted below.
          "/data/Services/copyparty/db"
          "/data/Services/copyparty/hist"
          "/data/Services/copyparty/shares.db*"
        ];
      };

      # Live SQLite databases, copied consistently before each Restic run.
      sqliteSnapshots = {
        enable = true;
        directory = "/data/Backups/sqlite";
        databases = {
          petitpecule = "/data/Services/nomad/volumes/*/petitpecule.db";
          copyparty-up2k = "/data/Services/copyparty/db/*/up2k.db";
          copyparty-shares = "/data/Services/copyparty/shares.db";
        };
      };
    };

    systemd.services.restic-backup = {
      requires = ["niks3-db-snapshot.service" "openbao-snapshot.service" "sqlite-snapshots.service"];
      after = ["niks3-db-snapshot.service" "openbao-snapshot.service" "sqlite-snapshots.service"];
    };

    system.autoUpgrade = {
      enable = true;
      flake = "${config.nixConfigPath}#homelab";
      dates = "daily";
      randomizedDelaySec = "45min";
    };
  };
}
