_: let
  runtime = ps: [ps.argon2-cffi ps.flask ps.waitress ps.webauthn];
  viewer = pkgs: let
    modules = pkgs.importNpmLock.buildNodeModules {
      npmRoot = ./vault;
      inherit (pkgs) nodejs;
    };
  in
    pkgs.runCommand "vault-viewer" {nativeBuildInputs = [pkgs.esbuild];} ''
      cp -r ${./vault} source
      chmod u+w source
      cd source
      ln -s ${modules}/node_modules node_modules
      mkdir "$out"
      cp index.html style.css *.woff2 OFL.txt "$out/"
      esbuild app.jsx reader.js --bundle --platform=browser --conditions=browser \
        --jsx-factory=h --alias:crypto=./crypto.js --outdir="$out"
    '';
in {
  perSystem = {pkgs, ...}: let
    python = pkgs.python3.withPackages (ps: runtime ps ++ [ps.pykeepass]);
  in {
    checks.vault-reader =
      pkgs.runCommand "vault-reader-test" {
        nativeBuildInputs = [pkgs.nodejs python];
        ASSETS = viewer pkgs;
        FONTCONFIG_FILE = pkgs.makeFontsConf {fontDirectories = [pkgs.dejavu_fonts];};
        PLAYWRIGHT = "${pkgs.playwright-driver}";
        CHROMIUM = "${pkgs.chromium}/bin/chromium";
      } ''
        export HOME="$TMPDIR"
        cd ${./vault}
        python3 -B test_server.py
        touch "$out"
      '';
  };

  flake.nixosModules.vaultReader = {
    config,
    pkgs,
    ...
  }: let
    python = pkgs.python3.withPackages runtime;
    server = "${python}/bin/python3 -IB ${./vault/server.py}";
    source = "/data/Secrets/KeePassXC/Sacha.kdbx";
    snapshot = "/run/vault-snapshot/current.kdbx";
    account = "vault-reader";
    setup = pkgs.runCommand "vault-set-password" {nativeBuildInputs = [pkgs.makeWrapper];} ''
      makeWrapper ${python}/bin/python3 "$out/bin/vault-set-password" \
        --add-flags "-IB ${./vault/server.py} setup"
    '';
  in {
    users.groups.${account} = {};
    users.users.${account} = {
      isSystemUser = true;
      group = account;
    };
    environment.systemPackages = [setup];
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
            ExecStart = "${server} ${viewer pkgs}";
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
