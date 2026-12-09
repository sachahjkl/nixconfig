{
  self,
  config,
  lib,
  options,
  pkgs,
  ...
}: let
  cfg = config.moshi;
  hasHjemUsers = lib.hasAttrByPath ["hjem" "users"] options;
  hasPersistDirs = lib.hasAttrByPath ["persist" "user" "directories"] options;
  hasSopsSecrets = lib.hasAttrByPath ["sops" "secrets"] options;
  hasUserName = lib.hasAttrByPath ["userName"] options;
  moshiHookPkg = self.packages.${pkgs.stdenv.hostPlatform.system}.moshiHook;
  hookTargets = ["claude" "opencode" "omp"];
  pairingTokenPath = "/run/secrets/moshi-pairing-token";
  # The generated OpenCode plugin always asks Moshi for approval. This function
  # lets it skip the request when OpenCode runs with session.permissions set to
  # autoaccept.
  autoacceptGuard = pkgs.writeText "moshi-autoaccept-guard.ts" ''
    function moshiAutoaccept(): boolean {
      try {
        const configHome = process.env.XDG_CONFIG_HOME ?? pathJoin(homedir(), ".config")
        let mode = JSON.parse(readFileSync(pathJoin(configHome, "opencode", "cli.json"), "utf8"))?.session?.permissions
        const inline = process.env.OPENCODE_CLI_CONFIG_CONTENT
        if (inline) mode = JSON.parse(inline)?.session?.permissions ?? mode
        return mode === "autoaccept"
      } catch {
        return false
      }
    }

  '';
  moshiSyncHooks = pkgs.writeShellScriptBin "moshi-sync-hooks" ''
    set -eu

    ${lib.getExe moshiHookPkg} install --target ${lib.concatStringsSep "," hookTargets}

    plugin="''${XDG_CONFIG_HOME:-$HOME/.config}/opencode/plugins/moshi-hooks.ts"
    if [ -f "$plugin" ] && ! ${lib.getExe pkgs.gnugrep} -q moshiAutoaccept "$plugin"; then
      ${lib.getExe pkgs.gawk} -v guard=${autoacceptGuard} '
        /^function requestMoshiApproval\(/ {
          while ((getline line < guard) > 0) print line
          inside = 1
        }
        { print }
        inside && /if \(!actionID\) return null/ {
          print "  if (moshiAutoaccept()) return null"
          inside = 0
        }
      ' "$plugin" > "$plugin.tmp"
      if ${lib.getExe pkgs.gnugrep} -q 'if (moshiAutoaccept()) return null' "$plugin.tmp"; then
        mv "$plugin.tmp" "$plugin"
      else
        rm -f "$plugin.tmp"
        printf 'moshi-sync-hooks: could not patch the OpenCode plugin\n' >&2
      fi
    fi
  '';
  moshiPair = pkgs.writeShellScriptBin "moshi-pair" ''
    set -eu

    if [ "$#" -lt 1 ]; then
      printf 'usage: moshi-pair <pairing-token>\n' >&2
      exit 1
    fi

    ${lib.getExe moshiHookPkg} pair --token "$1"
    ${lib.getExe moshiSyncHooks}
    ${pkgs.systemd}/bin/systemctl --user restart moshi-hook.service
    ${lib.getExe moshiHookPkg} status || true
  '';
  moshiPairFromSecret = pkgs.writeShellScriptBin "moshi-pair-from-secret" ''
    set -eu

    if [ ! -r ${lib.escapeShellArg pairingTokenPath} ]; then
      printf 'missing Moshi pairing token secret at %s\n' ${lib.escapeShellArg pairingTokenPath} >&2
      exit 1
    fi

    ${lib.getExe moshiPair} "$(${pkgs.coreutils}/bin/tr -d '\n' < ${lib.escapeShellArg pairingTokenPath})"
  '';
in {
  imports = [self.nixosModules.sops];

  options.moshi.enable = lib.mkEnableOption "Moshi hook daemon and helpers";

  config = lib.mkIf cfg.enable (lib.mkMerge [
    {
      environment.systemPackages = [
        moshiHookPkg
        moshiPair
        moshiSyncHooks
        moshiPairFromSecret
      ];

      systemd.user.services.moshi-hook = {
        description = "Moshi hook daemon";
        wantedBy = ["default.target"];
        after = ["network.target"];
        # The daemon runs netstat to find OpenCode servers.
        path = [pkgs.nettools];
        unitConfig = lib.optionalAttrs hasUserName {
          ConditionUser = config.userName;
        };
        serviceConfig = {
          Type = "simple";
          ExecStartPre = lib.getExe moshiSyncHooks;
          ExecStart = "${lib.getExe moshiHookPkg} serve";
          Restart = "on-failure";
          RestartSec = 5;
        };
      };
    }

    (lib.optionalAttrs hasPersistDirs {
      persist.user.directories = [
        ".config/moshi"
      ];
    })

    (lib.optionalAttrs (hasSopsSecrets && hasUserName) {
      sops.secrets."ai/moshi-pairing-token" = {
        sopsFile = builtins.path {
          path = self + /secrets/shared.yaml;
          name = "shared-secrets.yaml";
        };
        path = pairingTokenPath;
        owner = config.userName;
        group = "users";
        mode = "0400";
      };
    })

    (lib.optionalAttrs (hasHjemUsers && hasUserName) {
      hjem.users.${config.userName} = {
        # Point each shell at the account's runtime folder, where the user manager, its bus and
        # the moshi-hook socket live. SSH and Mosh shells get no XDG_RUNTIME_DIR from PAM, and
        # the shells of Rex terminals inherit /run/rex from the Rex server unit. With either,
        # `systemctl --user` finds no bus and the Moshi CLI misses its daemon socket. Rex clients
        # still find their server through REX_RUNTIME_DIR.
        files.".config/fish/conf.d/xdg-runtime-dir.fish".text = ''
          set -l runtime_dir "/run/user/"(id -u)
          if test "$XDG_RUNTIME_DIR" != "$runtime_dir"; and test -d "$runtime_dir"
            set -gx XDG_RUNTIME_DIR "$runtime_dir"
          end
        '';

        rum.programs.fish.functions.moshi-sync = ''
          ${lib.getExe moshiSyncHooks}
        '';
      };
    })
  ]);
}
