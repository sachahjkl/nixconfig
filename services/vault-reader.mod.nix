{inputs, ...}: {
  flake.nixosModules.vaultReader = {
    config,
    pkgs,
    ...
  }: let
    server = pkgs.callPackage (inputs.vault-reader + "/package.nix") {};
    source = "/data/Secrets/KeePassXC/Sacha.kdbx";
    snapshot = "/run/vault-snapshot/current.kdbx";
    account = "vault-reader";
  in {
    users.groups.${account} = {};
    users.users.${account} = {
      isSystemUser = true;
      group = account;
    };
    systemd = {
      tmpfiles.rules = [
        "d /data/VaultAuth 0700 ${account} ${account} -"
        "d /run/vault-snapshot 0750 ${config.userName} ${account} -"
      ];
      paths.vault-snapshot = {
        wantedBy = ["multi-user.target"];
        pathConfig.PathChanged = source;
      };
      services = {
        vault-snapshot = {
          description = "Publish an encrypted copy of the personal database";
          wantedBy = ["multi-user.target"];
          after = ["systemd-tmpfiles-setup.service"];
          unitConfig.RequiresMountsFor = ["/data/Secrets/KeePassXC"];
          serviceConfig = {
            Type = "oneshot";
            User = config.userName;
            Group = account;
            SupplementaryGroups = ["users"];
            ProtectSystem = "strict";
            ReadWritePaths = ["/run/vault-snapshot"];
            NoNewPrivileges = true;
            PrivateNetwork = true;
            ExecStartPre = "${pkgs.coreutils}/bin/install -m 0640 ${source} ${snapshot}.tmp";
            ExecStart = "${pkgs.coreutils}/bin/mv -fT ${snapshot}.tmp ${snapshot}";
            ExecStopPost = "${pkgs.coreutils}/bin/rm -f ${snapshot}.tmp";
          };
        };
        vault-reader = {
          description = "Read-only personal vault";
          wantedBy = ["multi-user.target"];
          wants = ["vault-snapshot.service"];
          after = ["vault-snapshot.service" "systemd-tmpfiles-setup.service"];
          unitConfig.RequiresMountsFor = ["/data/VaultAuth"];
          serviceConfig = {
            User = account;
            Group = account;
            ExecStart = "${server}/bin/vault.sacha.house";
            Restart = "on-failure";
            UMask = "0077";
            PrivateTmp = true;
            PrivateDevices = true;
            ProtectSystem = "strict";
            ProtectHome = true;
            InaccessiblePaths = ["/data/Secrets" "/data/Home"];
            ReadWritePaths = ["/data/VaultAuth"];
            NoNewPrivileges = true;
            ProtectKernelTunables = true;
            ProtectKernelModules = true;
            ProtectControlGroups = true;
            ProtectProc = "invisible";
            RestrictAddressFamilies = ["AF_INET" "AF_UNIX"];
            IPAddressDeny = "any";
            IPAddressAllow = "localhost";
            CapabilityBoundingSet = "";
            MemoryMax = "384M";
            LimitCORE = 0;
          };
        };
      };
    };
  };
}
