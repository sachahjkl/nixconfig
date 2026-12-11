{self, ...}: {
  flake.nixosModules.copyparty = {
    config,
    lib,
    pkgs,
    ...
  }: let
    cfg = config.services.copyparty;
    secretName = "copyparty/account-password";
    accountsTemplate = "copyparty-accounts.conf";
  in {
    imports = [self.nixosModules.sops];

    options.services.copyparty = {
      enable = lib.mkEnableOption "Copyparty file server and ShareX upload target";

      package = lib.mkPackageOption pkgs "copyparty" {};

      domain = lib.mkOption {
        type = lib.types.str;
        description = "Public domain serving Copyparty behind the reverse proxy.";
      };

      listenAddress = lib.mkOption {
        type = lib.types.str;
        default = "127.0.0.1";
        description = "Address on which Copyparty listens.";
      };

      port = lib.mkOption {
        type = lib.types.port;
        default = 3923;
        description = "HTTP port on which Copyparty listens.";
      };

      filesDir = lib.mkOption {
        type = lib.types.str;
        default = "/data/Share/copyparty";
        description = "Directory storing uploaded files served at the root volume.";
      };

      stateDir = lib.mkOption {
        type = lib.types.str;
        default = "/data/Services/copyparty";
        description = "Private directory storing salts, sessions, SQLite databases, and thumbnails.";
      };

      user = lib.mkOption {
        type = lib.types.str;
        default = "sacha";
        description = "Owner account name with full read-write-move-delete-admin access.";
      };

      fileKeyLength = lib.mkOption {
        type = lib.types.ints.positive;
        default = 4;
        description = "Length of the ?k= per-file access key required for anonymous downloads.";
      };

      sopsFile = lib.mkOption {
        type = lib.types.path;
        description = "Encrypted SOPS file containing the owner account password.";
      };

      passwordSopsKey = lib.mkOption {
        type = lib.types.str;
        default = "copyparty/password";
        description = "Key of the owner account password in the SOPS file.";
      };
    };

    config = lib.mkIf cfg.enable (let
      configFile = pkgs.writeText "copyparty.conf" ''
        [global]
          i: ${cfg.listenAddress}
          p: ${toString cfg.port}
          name: ${cfg.domain}
          site: https://${cfg.domain}/
          rproxy: -1
          xff-src: 127.0.0.0/8, ::1/128
          no-crt
          http-only
          e2dsa
          e2ts
          gauto: 50
          sort: -ts
          hist: ${cfg.stateDir}/hist
          dbpath: ${cfg.stateDir}/db
          shr: /share
          shr-db: ${cfg.stateDir}/shares.db
          shr-adm: ${cfg.user}

        [/]
          ${cfg.filesDir}
          accs:
            g: *
            A: ${cfg.user}
          flags:
            fk: ${toString cfg.fileKeyLength}
            chmod_d: 750
            chmod_f: 640
      '';
    in {
      # Pinned like traefik, openbao, and docker-registry so directory ownership never drifts.
      users.groups.copyparty.gid = 983;
      users.users.copyparty = {
        isSystemUser = true;
        uid = 983;
        group = "copyparty";
        description = "Copyparty file server";
      };

      sops = {
        secrets.${secretName} = {
          inherit (cfg) sopsFile;
          key = cfg.passwordSopsKey;
          owner = "copyparty";
          group = "copyparty";
          mode = "0400";
          restartUnits = ["copyparty.service"];
        };

        templates.${accountsTemplate} = {
          owner = "copyparty";
          group = "copyparty";
          mode = "0400";
          restartUnits = ["copyparty.service"];
          content = ''
            [accounts]
              ${cfg.user}: ${config.sops.placeholder.${secretName}}
          '';
        };
      };

      systemd = {
        tmpfiles.rules = [
          "d ${cfg.filesDir} 0750 copyparty copyparty -"
          "Z ${cfg.filesDir} - copyparty copyparty -"
          "d ${cfg.stateDir} 0700 copyparty copyparty -"
          "d ${cfg.stateDir}/config 0700 copyparty copyparty -"
          "d ${cfg.stateDir}/db 0700 copyparty copyparty -"
          "d ${cfg.stateDir}/hist 0700 copyparty copyparty -"
          "Z ${cfg.stateDir} - copyparty copyparty -"
        ];

        services.copyparty = {
          description = "Copyparty file server";
          wants = ["network-online.target"];
          after = ["network-online.target"];
          wantedBy = ["multi-user.target"];
          unitConfig.RequiresMountsFor = [cfg.filesDir cfg.stateDir];
          environment = {
            PYTHONUNBUFFERED = "x";
            XDG_CONFIG_HOME = "${cfg.stateDir}/config";
          };
          serviceConfig = {
            Type = "notify";
            User = "copyparty";
            Group = "copyparty";
            WorkingDirectory = cfg.stateDir;
            ExecStart = "${lib.getExe cfg.package} -c ${configFile} -c ${config.sops.templates.${accountsTemplate}.path}";
            ExecReload = "${pkgs.coreutils}/bin/kill -s USR1 $MAINPID";
            Restart = "on-failure";
            RestartSec = "5s";
            AmbientCapabilities = "";
            CapabilityBoundingSet = "";
            DevicePolicy = "closed";
            LockPersonality = true;
            NoNewPrivileges = true;
            PrivateDevices = true;
            PrivateTmp = true;
            ProtectClock = true;
            ProtectControlGroups = true;
            ProtectHome = true;
            ProtectHostname = true;
            ProtectKernelLogs = true;
            ProtectKernelModules = true;
            ProtectKernelTunables = true;
            ProtectProc = "invisible";
            ProtectSystem = "strict";
            ReadWritePaths = [cfg.filesDir cfg.stateDir];
            RemoveIPC = true;
            RestrictAddressFamilies = ["AF_INET" "AF_INET6" "AF_UNIX"];
            RestrictNamespaces = true;
            RestrictRealtime = true;
            RestrictSUIDSGID = true;
            UMask = "0027";
          };
        };
      };
    });
  };
}
