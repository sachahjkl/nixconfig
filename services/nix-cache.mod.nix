{
  inputs,
  self,
  ...
}: {
  flake.nixosModules.nixCache = {
    config,
    lib,
    options,
    pkgs,
    ...
  }: let
    cfg = config.services.nixCache;
    niks3Pkgs = inputs.niks3.packages.${pkgs.stdenv.hostPlatform.system};
    hasPersistDirs = lib.hasAttrByPath ["persist" "system" "directories"] options;

    signingKeySecret = "nix-cache/signing-key";
    apiTokenSecret = "nix-cache/api-token";
    s3AccessKeySecret = "nix-cache/s3-access-key";
    s3SecretKeySecret = "nix-cache/s3-secret-key";

    niks3Secret = sopsKey: {
      inherit (cfg) sopsFile;
      key = sopsKey;
      owner = "niks3";
      group = "niks3";
      mode = "0400";
      restartUnits = ["niks3.service"];
    };
  in {
    imports = [
      self.nixosModules.sops
      inputs.niks3.nixosModules.niks3
      inputs.niks3.nixosModules.niks3-auto-upload
    ];

    options.services.nixCache = {
      enable = lib.mkEnableOption "S3-backed Nix binary cache (niks3)";

      httpAddr = lib.mkOption {
        type = lib.types.str;
        default = "127.0.0.1:5000";
        description = "Loopback HTTP address for niks3-server behind the reverse proxy.";
      };

      cacheUrl = lib.mkOption {
        type = lib.types.str;
        default = "https://cache.froment.software";
        description = "Public URL advertised on the landing page and cache config.";
      };

      githubActionsOwners = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [];
        example = ["sachahjkl"];
        description = "GitHub owners whose Actions workflows may push with an OIDC token (Mic92/niks3-action).";
      };

      priority = lib.mkOption {
        type = lib.types.int;
        default = 41;
        description = "Priority in nix-cache-info. Values above 40 sort after cache.nixos.org.";
      };

      readRedirectTTL = lib.mkOption {
        type = lib.types.str;
        default = "15m";
        description = "Lifetime of presigned S3 URLs returned in 307 redirects for NAR downloads.";
      };

      sopsFile = lib.mkOption {
        type = lib.types.path;
        description = "SOPS file containing the signing key, API token, and S3 credentials.";
      };

      signingKeySopsKey = lib.mkOption {
        type = lib.types.str;
        default = signingKeySecret;
        description = "Key of the Nix cache signing key in the SOPS file.";
      };

      apiTokenSopsKey = lib.mkOption {
        type = lib.types.str;
        default = apiTokenSecret;
        description = "Key of the niks3 API token (>= 36 characters) in the SOPS file.";
      };

      s3 = {
        endpoint = lib.mkOption {
          type = lib.types.str;
          example = "s3.eu-paris.megas4.com";
          description = "S3-compatible endpoint hostname.";
        };

        bucket = lib.mkOption {
          type = lib.types.str;
          example = "homelab-nix-cache";
          description = "Dedicated S3 bucket storing the Nix binary cache.";
        };

        region = lib.mkOption {
          type = lib.types.str;
          default = "eu-paris";
          description = "S3 region used for request signing.";
        };

        bucketLookup = lib.mkOption {
          type = lib.types.enum ["auto" "dns" "path"];
          default = "path";
          description = "S3 addressing style.";
        };

        accessKeySopsKey = lib.mkOption {
          type = lib.types.str;
          default = s3AccessKeySecret;
          description = "Key of the S3 access key in the SOPS file.";
        };

        secretKeySopsKey = lib.mkOption {
          type = lib.types.str;
          default = s3SecretKeySecret;
          description = "Key of the S3 secret key in the SOPS file.";
        };
      };

      autoUpload.enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Upload local Nix builds automatically via post-build-hook.";
      };

      gc = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Run periodic garbage collection of expired closures in S3.";
        };

        olderThan = lib.mkOption {
          type = lib.types.str;
          default = "720h";
          description = "Closure age threshold before garbage collection (Go duration).";
        };

        failedUploadsOlderThan = lib.mkOption {
          type = lib.types.str;
          default = "6h";
          description = "Age threshold before cleaning up incomplete uploads (Go duration).";
        };

        schedule = lib.mkOption {
          type = lib.types.str;
          default = "daily";
          description = "Systemd calendar schedule for garbage collection.";
        };
      };

      snapshotDir = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        example = "/data/Backups/niks3";
        description = "Optional directory receiving a consistent pg_dump before Restic runs.";
      };
    };

    config = lib.mkIf cfg.enable (lib.mkMerge [
      {
        environment.systemPackages = [niks3Pkgs.niks3];

        sops.secrets = {
          ${signingKeySecret} = niks3Secret cfg.signingKeySopsKey;
          ${apiTokenSecret} = niks3Secret cfg.apiTokenSopsKey;
          ${s3AccessKeySecret} = niks3Secret cfg.s3.accessKeySopsKey;
          ${s3SecretKeySecret} = niks3Secret cfg.s3.secretKeySopsKey;
        };

        services.niks3 = {
          enable = true;
          package = niks3Pkgs.niks3;
          serverPackage = niks3Pkgs.niks3-server;
          inherit (cfg) httpAddr cacheUrl priority;
          # MEGA S4 does not implement S3 bucket lifecycle configuration APIs;
          # niks3 gc cleans failed uploads instead.
          abortIncompleteUploadsDays = 0;

          database.createLocally = true;

          s3 = {
            inherit (cfg.s3) endpoint bucket region bucketLookup;
            useSSL = true;
            accessKeyFile = config.sops.secrets.${s3AccessKeySecret}.path;
            secretKeyFile = config.sops.secrets.${s3SecretKeySecret}.path;
          };

          apiTokenFile = config.sops.secrets.${apiTokenSecret}.path;
          signKeyFiles = [config.sops.secrets.${signingKeySecret}.path];

          readProxy = {
            enable = true;
            redirectTTL = cfg.readRedirectTTL;
          };

          gc = {
            inherit (cfg.gc) enable olderThan failedUploadsOlderThan schedule;
          };

          # Fork pull requests receive no OIDC token, so only workflows of these owners push.
          oidc.providers = lib.mkIf (cfg.githubActionsOwners != []) {
            github = {
              issuer = "https://token.actions.githubusercontent.com";
              audience = cfg.cacheUrl;
              boundClaims.repository_owner = cfg.githubActionsOwners;
            };
          };
        };

        services.niks3-auto-upload = lib.mkIf cfg.autoUpload.enable {
          enable = true;
          package = niks3Pkgs.niks3-hook;
          serverUrl = "http://${cfg.httpAddr}";
          authTokenFile = config.sops.secrets.${apiTokenSecret}.path;
        };
      }

      (lib.optionalAttrs hasPersistDirs {
        persist.system.directories = ["/var/lib/postgresql"];
      })

      (lib.mkIf (cfg.snapshotDir != null) {
        systemd = {
          tmpfiles.rules = [
            "d ${cfg.snapshotDir} 0700 postgres postgres -"
          ];

          services.niks3-db-snapshot = {
            description = "Save a consistent PostgreSQL dump of the niks3 database";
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
              target=${lib.escapeShellArg cfg.snapshotDir}/niks3.dump
              partial="$target.partial"
              rm -f "$partial"
              ${config.services.postgresql.package}/bin/pg_dump --format=custom --file="$partial" niks3
              mv -f "$partial" "$target"
            '';
          };
        };
      })
    ]);
  };

  flake.nixosModules.nixCacheUploader = {
    config,
    lib,
    pkgs,
    ...
  }: let
    cfg = config.services.nixCacheUploader;
    niks3Pkgs = inputs.niks3.packages.${pkgs.stdenv.hostPlatform.system};
    secretName = "nix-cache/uploader-api-token";
  in {
    imports = [
      self.nixosModules.sops
      inputs.niks3.nixosModules.niks3-auto-upload
    ];

    options.services.nixCacheUploader = {
      enable = lib.mkEnableOption "automatic upload of local Nix builds to niks3";

      serverUrl = lib.mkOption {
        type = lib.types.str;
        default = "https://cache.froment.software";
        description = "niks3 server URL receiving build uploads.";
      };

      sopsFile = lib.mkOption {
        type = lib.types.path;
        default = builtins.path {
          path = self + /secrets/shared.yaml;
          name = "shared-secrets.yaml";
        };
        description = "SOPS file containing the niks3 API token.";
      };

      apiTokenSopsKey = lib.mkOption {
        type = lib.types.str;
        default = "nix-cache/api-token";
        description = "Key of the niks3 API token in the SOPS file.";
      };
    };

    config = lib.mkIf cfg.enable {
      environment.systemPackages = [niks3Pkgs.niks3];

      sops.secrets.${secretName} = {
        inherit (cfg) sopsFile;
        key = cfg.apiTokenSopsKey;
        owner = "root";
        group = "root";
        mode = "0400";
      };

      services.niks3-auto-upload = {
        enable = true;
        package = niks3Pkgs.niks3-hook;
        inherit (cfg) serverUrl;
        authTokenFile = config.sops.secrets.${secretName}.path;
      };
    };
  };
}
