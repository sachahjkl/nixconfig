{self, ...}: {
  flake.nixosModules.ziplinePlatform = {
    config,
    lib,
    pkgs,
    ...
  }: let
    cfg = config.services.ziplinePlatform;
    coreSecret = "zipline/core-secret";
    adminPasswordSecret = "zipline/admin-password";
    envTemplate = "zipline.env";
  in {
    imports = [self.nixosModules.sops];

    options.services.ziplinePlatform = {
      enable = lib.mkEnableOption "Zipline file host and ShareX upload target";

      domain = lib.mkOption {
        type = lib.types.str;
        description = "Public domain serving Zipline behind the reverse proxy.";
      };

      port = lib.mkOption {
        type = lib.types.port;
        default = 3000;
        description = "Loopback HTTP port on which Zipline listens.";
      };

      filesDir = lib.mkOption {
        type = lib.types.str;
        default = "/data/Share/zipline";
        description = "Directory storing uploaded files and thumbnails.";
      };

      snapshotDir = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = "/data/Backups/zipline";
        description = "Directory receiving a consistent PostgreSQL dump before Restic runs.";
      };

      user = lib.mkOption {
        type = lib.types.str;
        default = "sacha";
        description = "Initial SUPERADMIN account name created on first start.";
      };

      sopsFile = lib.mkOption {
        type = lib.types.path;
        description = "Encrypted SOPS file containing zipline/core-secret and zipline/admin-password.";
      };
    };

    config = lib.mkIf cfg.enable (lib.mkMerge [
      {
        # Pinned like traefik, openbao, and docker-registry so filesDir ownership never drifts.
        users.groups.zipline.gid = 982;
        users.users.zipline = {
          isSystemUser = true;
          uid = 982;
          group = "zipline";
          description = "Zipline file server";
        };

        sops = {
          secrets = {
            ${coreSecret} = {
              inherit (cfg) sopsFile;
              mode = "0400";
              restartUnits = ["zipline.service"];
            };
            ${adminPasswordSecret} = {
              inherit (cfg) sopsFile;
              mode = "0400";
            };
          };

          templates.${envTemplate} = {
            owner = "zipline";
            group = "zipline";
            mode = "0400";
            restartUnits = ["zipline.service"];
            content = ''
              CORE_SECRET=${config.sops.placeholder.${coreSecret}}
            '';
          };
        };

        services.zipline = {
          enable = true;
          database.createLocally = true;
          environmentFiles = [config.sops.templates.${envTemplate}.path];
          settings = {
            CORE_HOSTNAME = "127.0.0.1";
            CORE_PORT = cfg.port;
            CORE_DEFAULT_DOMAIN = cfg.domain;
            CORE_RETURN_HTTPS_URLS = "true";
            CORE_TRUST_PROXY = "true";
            CORE_TRUSTED_PROXIES = "127.0.0.1,::1";
            DATASOURCE_TYPE = "local";
            DATASOURCE_LOCAL_DIRECTORY = cfg.filesDir;
            CORE_TEMP_DIRECTORY = "${cfg.filesDir}/.tmp";
            FILES_ROUTE = "/";
            FILES_MAX_FILE_SIZE = "4gb";
            CHUNKS_ENABLED = "true";
            CHUNKS_MAX = "4gb";
            CHUNKS_SIZE = "50mb";
            FEATURES_THUMBNAILS_INSTANTANEOUS = "true";
            FEATURES_USER_REGISTRATION = "false";
          };
        };

        systemd = {
          tmpfiles.rules = [
            "d ${cfg.filesDir} 0750 zipline zipline -"
            "d ${cfg.filesDir}/.tmp 0750 zipline zipline -"
            "Z ${cfg.filesDir} - zipline zipline -"
          ];

          services = {
            zipline = {
              unitConfig.RequiresMountsFor = [cfg.filesDir];
              serviceConfig = {
                DynamicUser = lib.mkForce false;
                PrivateUsers = lib.mkForce false;
                ReadWritePaths = [cfg.filesDir];
                Restart = "on-failure";
                RestartSec = "5s";
                UMask = lib.mkForce "0027";
              };
            };

            zipline-setup = {
              description = "Claim Zipline first-time SUPERADMIN setup over loopback";
              requires = ["zipline.service"];
              after = ["zipline.service"];
              wantedBy = ["multi-user.target"];
              path = [pkgs.coreutils pkgs.curl pkgs.jq];
              serviceConfig = {
                Type = "oneshot";
                User = "root";
                UMask = "0077";
              };
              script = ''
                set -euo pipefail
                base="http://127.0.0.1:${toString cfg.port}"

                ready=0
                for _ in $(seq 1 60); do
                  code="$(curl -s -o /dev/null -w '%{http_code}' "$base/api/setup" || true)"
                  if [ "$code" != "000" ] && [ "$code" != "502" ] && [ "$code" != "503" ]; then
                    ready=1
                    break
                  fi
                  sleep 1
                done

                if [ "$ready" -ne 1 ]; then
                  echo "zipline-setup: Zipline did not become ready on $base" >&2
                  exit 1
                fi

                if [ "$code" != "200" ]; then
                  exit 0
                fi

                password="$(cat ${lib.escapeShellArg config.sops.secrets.${adminPasswordSecret}.path})"
                jq -nc --arg u ${lib.escapeShellArg cfg.user} --arg p "$password" '{username: $u, password: $p}' \
                  | curl -fsS -X POST "$base/api/setup" -H 'Content-Type: application/json' --data-binary @- >/dev/null
              '';
            };
          };
        };
      }

      (lib.mkIf (cfg.snapshotDir != null) {
        systemd = {
          tmpfiles.rules = [
            "d ${cfg.snapshotDir} 0700 postgres postgres -"
          ];

          services.zipline-db-snapshot = {
            description = "Save a consistent PostgreSQL dump of the Zipline database";
            requires = ["postgresql.service"];
            after = ["postgresql.service"];
            unitConfig.RequiresMountsFor = [cfg.snapshotDir];
            serviceConfig = {
              Type = "oneshot";
              User = "postgres";
              Group = "postgres";
              # /data/Backups is 2770 root:users on the homelab; join users to traverse it.
              SupplementaryGroups = ["users"];
              UMask = "0077";
              NoNewPrivileges = true;
              PrivateTmp = true;
              ProtectSystem = "strict";
              ProtectHome = true;
              ReadWritePaths = [cfg.snapshotDir];
            };
            script = ''
              set -euo pipefail
              target=${lib.escapeShellArg cfg.snapshotDir}/zipline.dump
              partial="$target.partial"
              rm -f "$partial"
              ${config.services.postgresql.package}/bin/pg_dump --format=custom --file="$partial" zipline
              mv -f "$partial" "$target"
            '';
          };
        };
      })
    ]);
  };
}
