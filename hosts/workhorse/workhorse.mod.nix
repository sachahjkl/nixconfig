{
  self,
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
  in {
    imports = [
      self.nixosModules.disko
      self.diskoConfigurations.workhorse
      self.nixosModules.deployUser
      self.nixosModules.server
      self.nixosModules.containerHost
      self.nixosModules.nixCacheUploader
      self.nixosModules.resticBackup
      self.nixosModules.workhorse-hardware
    ];

    networking.hostId = "c0de2388";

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

    # Accessible over Tailscale only (ts0 is trusted; port 4096 is closed on the public NIC).
    opencode.server = {
      enable = true;
      hostname = "0.0.0.0";
      port = 4096;
      passwordFile = config.sops.secrets."opencode/server-password".path;
      cors = ["https://workhorse.panthera-python.ts.net"];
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

      resticBackup = {
        enable = true;
        environmentFile = config.sops.secrets."restic/environment".path;
        passwordFile = config.sops.secrets."restic/password".path;
        paths = [
          "/persist/var/lib/sops-nix"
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

    # Publish opencode.server over Tailnet HTTPS (https://workhorse.panthera-python.ts.net).
    # The serve rule lives in the tailscaled state: it waits for the node to log in, then
    # sets the rule once. A simple service does not block a switch while Tailscale is logged out.
    systemd.services.workhorse-tailscale-serve = {
      description = "Expose OpenCode server over Tailscale Serve HTTPS";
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
      '';
    };

    system.autoUpgrade = {
      enable = true;
      flake = "${config.nixConfigPath}#workhorse";
      dates = "daily";
      randomizedDelaySec = "45min";
    };
  };
}
