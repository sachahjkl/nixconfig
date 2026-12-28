{self, ...}: {
  flake.nixosModules.homelabSecrets = {
    config,
    lib,
    ...
  }: let
    inherit
      (lib)
      mkEnableOption
      mkIf
      mkOption
      mkDefault
      types
      ;
    cfg = config.homelab.sops;
  in {
    options.homelab.sops = {
      enable = mkEnableOption "sops-nix integration for the homelab host";

      defaultSopsFile = mkOption {
        type = types.nullOr types.path;
        default = self + /secrets/homelab.yaml;
        description = "Encrypted SOPS file used by the homelab host.";
      };

      ageKeyFile = mkOption {
        type = types.str;
        default = "/persist/var/lib/sops-nix/key.txt";
        description = "Age key file used by sops-nix on the homelab host.";
      };
    };

    config = mkIf cfg.enable {
      sharedSops = {
        enable = true;
        inherit (cfg) defaultSopsFile ageKeyFile;
        passwordHashSecretName = "shared/password-hash";
        passwordHashSopsFile = builtins.path {
          path = self + /secrets/shared.yaml;
          name = "shared-secrets.yaml";
        };
      };

      sops.secrets = {
        "vault-reader/password-hash" = {
          owner = "root";
          group = "root";
          mode = "0400";
          restartUnits = ["vault-reader.service"];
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

        "observability/grafana-environment" = {
          owner = "root";
          group = "root";
          mode = "0400";
          restartUnits = ["docker-grafana.service"];
        };

        "observability/otlp-htpasswd" = {
          owner = "root";
          group = "traefik";
          mode = "0440";
          restartUnits = ["traefik.service"];
        };

        "web-terminal/htpasswd" = {
          owner = "root";
          group = "traefik";
          mode = "0440";
          restartUnits = ["traefik.service"];
        };

        "superadmin/htpasswd" = {
          owner = "root";
          group = "traefik";
          mode = "0440";
          restartUnits = ["traefik.service"];
        };

        "filebrowser/admin-password" = {
          owner = "filebrowser";
          group = "filebrowser";
          mode = "0400";
          restartUnits = ["filebrowser.service"];
        };

        "opencode/server-password" = {
          owner = "root";
          group = "root";
          mode = "0400";
          restartUnits = ["opencode.service"];
        };

        "opencode-telegram/bot-token" = {
          owner = "root";
          group = "root";
          mode = "0400";
          restartUnits = ["opencode-telegram-bot.service"];
        };
      };

      systemd.services.vault-reader.serviceConfig.LoadCredential = [
        "password-hash:${config.sops.secrets."vault-reader/password-hash".path}"
      ];

      services.resticBackup = {
        environmentFile = mkDefault config.sops.secrets."restic/environment".path;
        passwordFile = mkDefault config.sops.secrets."restic/password".path;
      };
    };
  };
}
