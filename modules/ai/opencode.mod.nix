{
  inputs,
  lib,
  self,
  ...
}: {
  flake.lib.opencode = {
    defaultSettings = homeDirectory: let
      extensionDirectory = "${homeDirectory}/.local/share/opencode/nix-extensions";
    in {
      update = "disable";
      share = "disabled";
      skills = ["${extensionDirectory}/skills"];
      # The last matching rule wins. Allow shell commands, and ask before
      # commands that delete data, discard Git work, or change the system.
      permissions =
        [
          {
            action = "shell";
            resource = "*";
            effect = "allow";
          }
        ]
        ++ map (resource: {
          action = "shell";
          inherit resource;
          effect = "ask";
        }) [
          "rm *"
          "sudo *"
          "dd *"
          "mkfs*"
          "shutdown *"
          "reboot *"
          "poweroff *"
          "systemctl poweroff *"
          "systemctl reboot *"
          "git reset --hard*"
          "git clean *"
          "git push --force*"
          "git push -f*"
        ]
        ++ [
          {
            action = "external_directory";
            resource = "${homeDirectory}/Projects/*";
            effect = "allow";
          }
          {
            action = "webfetch";
            resource = "*";
            effect = "allow";
          }
          {
            action = "websearch";
            resource = "*";
            effect = "allow";
          }
          {
            action = "skill";
            resource = "*";
            effect = "allow";
          }
        ];
      watcher.ignore = [
        ".direnv/**"
        ".git/**"
        "dist/**"
        "node_modules/**"
        "result/**"
      ];
    };

    defaultCliSettings = _: {
      "$schema" = "https://opencode.ai/v2/cli.json";
      attention.enabled = true;
      animations = true;
      debug = {
        devtools = true;
        turn_tokens = false;
      };
      diffs = {
        view = "split";
        wrap = "word";
      };
      prompt.image_preview = true;
      scroll.acceleration = true;
      session = {
        image_preview = true;
        scrollbar = true;
        sidebar = "auto";
        thinking = "show";
      };
      tabs = {
        enabled = true;
        layout = "vertical";
        scope = "global";
        vertical = false;
      };
      terminal.copy = "manual";
      theme = {
        mode = "system";
        name = "opencode";
      };
    };

    mkOpenCodeAgents = pkgs:
      pkgs.writeText "AGENTS.md" (builtins.readFile (self + /modules/ai/instructions.md));

    mkOpenCodeConfig = {
      homeDirectory,
      pkgs,
      settings ? {},
    }:
      pkgs.writeText "opencode-managed.json" (
        builtins.toJSON (
          {
            "$schema" = "https://opencode.ai/config.json";
          }
          // lib.recursiveUpdate (self.lib.opencode.defaultSettings homeDirectory) settings
        )
      );

    mkOpenCodeCliConfig = {
      homeDirectory,
      pkgs,
      settings ? {},
    }:
      pkgs.writeText "cli.json" (
        builtins.toJSON (lib.recursiveUpdate (self.lib.opencode.defaultCliSettings homeDirectory) settings)
      );
  };

  flake.nixosModules.opencode = {
    config,
    lib,
    pkgs,
    ...
  }: let
    cfg = config.opencode;
    inherit (lib) mkEnableOption mkIf mkOption types;
    extensionDirectory = "${config.homeDirectory}/.local/share/opencode/nix-extensions";

    opencodeConfig = self.lib.opencode.mkOpenCodeConfig {
      inherit (config) homeDirectory;
      inherit pkgs;
      inherit (cfg) settings;
    };
    opencodeAgents = self.lib.opencode.mkOpenCodeAgents pkgs;
    projectPlugin = pkgs.writeText "keepassxc.ts" ''
      export { default } from "${extensionDirectory}/plugins/keepassxc/index.ts";
    '';
    opencodeCliConfig = self.lib.opencode.mkOpenCodeCliConfig {
      inherit (config) homeDirectory;
      inherit pkgs;
      settings = cfg.initialCliSettings;
    };

    packagedOpenCode = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.opencode;
    stableOpenCodeVersion = "2.7.0";
    upstreamOpencode =
      if lib.versionOlder packagedOpenCode.version stableOpenCodeVersion
      then
        packagedOpenCode.overrideAttrs {
          version = stableOpenCodeVersion;
          src = pkgs.fetchurl {
            url = "https://github.com/anomalyco/opencode/releases/download/v${stableOpenCodeVersion}/opencode-linux-x64.tar.gz";
            hash = "sha256-2jB5rQqA+ixMdRrFoU4db3h38lKcvEF6A5/lY+cXHGA=";
          };
          meta = packagedOpenCode.meta // {changelog = "https://github.com/anomalyco/opencode/releases/tag/v${stableOpenCodeVersion}";};
        }
      else packagedOpenCode;
    mcpNixos = pkgs.mcp-nixos;

    wrappedOpenCode = pkgs.writeShellScriptBin "opencode" ''
      export PATH="${lib.makeBinPath [mcpNixos]}:$PATH"
      # The Agent SDK labels requests sdk-ts when this is unset, and Anthropic then drains the
      # 5-hour plan limit about twice as fast (anomalyco/opencode#61072).
      export CLAUDE_CODE_ENTRYPOINT="''${CLAUDE_CODE_ENTRYPOINT:-opencode}"
      exec ${lib.getExe upstreamOpencode} "$@"
    '';

    opencodeServer = pkgs.writeShellScript "opencode-server" (''
        set -eu
        password="$(cat "$CREDENTIALS_DIRECTORY/password")"
      ''
      + (
        if cfg.server.service
        then ''
          # The user's service reads its password from service.json, not from the environment.
          # Write the password there and keep the other keys that OpenCode stores in the file.
          file="$HOME/.config/opencode/service.json"
          mkdir -p "$(dirname "$file")"
          [ -s "$file" ] || echo '{}' > "$file"
          ${lib.getExe pkgs.jq} --arg password "$password" '.password = $password' "$file" > "$file.tmp"
          chmod 600 "$file.tmp"
          mv "$file.tmp" "$file"
          exec ${lib.getExe wrappedOpenCode} serve --service \
        ''
        else ''
          export OPENCODE_SERVER_PASSWORD="$password"
          exec ${lib.getExe wrappedOpenCode} serve \
        ''
      )
      + ''
        --hostname ${lib.escapeShellArg cfg.server.hostname} \
        --port ${toString cfg.server.port} \
        ${lib.concatMapStringsSep " " (origin: "--cors ${lib.escapeShellArg origin}") cfg.server.cors}
      '');

    opencodeCompletions = pkgs.runCommand "opencode-completions" {} ''
      mkdir -p $out/share/fish/vendor_completions.d
      mkdir -p $out/share/bash-completion/completions
      mkdir -p $out/share/zsh/site-functions
      export HOME=$TMPDIR

      ${lib.getExe upstreamOpencode} --completions fish > $out/share/fish/vendor_completions.d/opencode.fish
      ${lib.getExe upstreamOpencode} --completions bash > $out/share/bash-completion/completions/opencode
      ${lib.getExe upstreamOpencode} --completions zsh > $out/share/zsh/site-functions/_opencode
    '';
  in {
    options.opencode = {
      enable = mkOption {
        type = types.bool;
        default = true;
        description = "Whether to initialize writable OpenCode configuration files.";
      };

      settings = mkOption {
        type = types.attrs;
        default = {};
        description = "Settings merged into opencode.jsonc at each activation. They replace the same keys in the file and keep the other keys.";
      };

      initialCliSettings = mkOption {
        type = types.attrs;
        default = {};
        description = "Settings used only when the writable OpenCode CLI configuration is first created.";
      };

      session.enable = mkEnableOption "the OpenCode server (opencode serve --service) as a service of the user's graphical session";

      server = {
        enable = mkEnableOption "OpenCode API and web server";

        hostname = mkOption {
          type = types.str;
          default = "127.0.0.1";
          description = "Address on which the OpenCode server listens.";
        };

        port = mkOption {
          type = types.port;
          default = 4096;
          description = "Port on which the OpenCode server listens.";
        };

        service = mkEnableOption "running the server as the user's OpenCode service (serve --service), which the terminal clients of this host attach to";

        passwordFile = mkOption {
          type = types.nullOr types.str;
          default = null;
          description = "File containing the OpenCode server password.";
        };

        cors = mkOption {
          type = types.listOf types.str;
          default = [];
          description = "Browser origins allowed to call the OpenCode server.";
        };
      };
    };

    config = mkIf cfg.enable {
      persist.user.directories = [
        ".config/opencode"
        ".local/share/opencode"
        # the browse MCP server (opencode.jsonc: ~/.local/bin/browse mcp), which updates itself there
        ".local/bin"
        # its paired browsers and its relay's token: without them the extension must be paired
        # again after each boot
        ".config/browse"
        ".local/share/browse"
      ];

      environment = {
        systemPackages = [wrappedOpenCode opencodeCompletions];
      };

      # Merge the Nix settings into opencode.jsonc at each activation.
      # Nix settings replace the same keys. Other keys in the file stay.
      system.userActivationScripts.opencodeConfig = ''
        if [ "$HOME" = ${lib.escapeShellArg config.homeDirectory} ]; then
          opencodeConfigFile="$HOME/.config/opencode/opencode.jsonc"
          mkdir -p "$HOME/.config/opencode"
          if [ ! -e "$opencodeConfigFile" ]; then
            ${lib.getExe pkgs.jq} . ${opencodeConfig} > "$opencodeConfigFile"
          elif ${lib.getExe pkgs.jq} --slurpfile managed ${opencodeConfig} '. * $managed[0]' \
            "$opencodeConfigFile" > "$opencodeConfigFile.tmp"; then
            mv "$opencodeConfigFile.tmp" "$opencodeConfigFile"
          else
            rm -f "$opencodeConfigFile.tmp"
            echo "warning: cannot read $opencodeConfigFile as JSON (comments?). The Nix OpenCode settings were not applied." >&2
          fi
        fi
      '';

      assertions = [
        {
          assertion = !cfg.server.enable || cfg.server.passwordFile != null;
          message = "opencode.server.passwordFile must be set when the OpenCode server is enabled.";
        }
      ];

      systemd = {
        user = {
          tmpfiles.users.${config.userName}.rules =
            [
              "d ${config.homeDirectory}/.config/opencode 0700 - - -"
              "d ${extensionDirectory} 0700 - - -"
              "L+ ${config.homeDirectory}/.config/opencode/AGENTS.md - - - - ${opencodeAgents}"
              "C ${config.homeDirectory}/.config/opencode/cli.json 0644 - - - ${opencodeCliConfig}"
              "L+ ${extensionDirectory}/skills - - - - ${inputs.skills}"
              # The plugins (sachahjkl/opencode-plugins) at a stable path for the "plugins" list of opencode.jsonc:
              # ${extensionDirectory}/plugins/{session-mail,secrets,keepassxc}.
              "L+ ${extensionDirectory}/plugins - - - - ${inputs.opencode-plugins.packages.${pkgs.stdenv.hostPlatform.system}.default}"
            ]
            ++ lib.optionals (builtins.elem config.networking.hostName ["house-desktop" "workhorse"]) [
              "d ${config.homeDirectory}/.config/opencode/plugins 0700 - - -"
              "L+ ${config.homeDirectory}/.config/opencode/plugins/keepassxc.ts - - - - ${projectPlugin}"
            ];

          services = {
            # The server the OpenCode apps and terminals attach to, started with the session rather
            # than by hand from a terminal.
            opencode = mkIf cfg.session.enable {
              description = "OpenCode server of the user's session";
              wantedBy = ["graphical-session.target"];
              after = ["graphical-session.target"];
              # It runs the agents' sessions: a system switch must not cut them. A new version runs
              # from the next login, or after `systemctl --user restart opencode`. Until then, the
              # first client of the new version replaces the server outside this unit.
              restartIfChanged = false;
              # The session's PATH, which uwsm gives the user manager, not the few tools NixOS puts
              # in a unit's own PATH: the agents' tools (git, nix, cargo...) come from it.
              environment.PATH = lib.mkForce null;
              serviceConfig = {
                # A client that finds a server of another version replaces it itself, outside this
                # unit. serve --service then exits at once while that server lives on, and the unit
                # looks dead. Stop such a server first, so a start or a restart owns the new one.
                ExecStartPre = "-${lib.getExe wrappedOpenCode} service stop";
                ExecStart = "${lib.getExe wrappedOpenCode} serve --service";
                WorkingDirectory = "%h";
                Restart = "on-failure";
                RestartSec = 5;
              };
            };

            # The browse relay, which the browser's extension and the browse MCP servers connect to,
            # running with the session instead of started by hand. browse updates itself in
            # ~/.local/bin and exits for the new version: it comes back at once.
            browse-relay = mkIf cfg.session.enable {
              description = "browse relay of the user's session";
              wantedBy = ["graphical-session.target"];
              after = ["graphical-session.target"];
              unitConfig.ConditionPathExists = "%h/.local/bin/browse";
              # The session's PATH, not the few tools NixOS puts in a unit's own PATH.
              environment.PATH = lib.mkForce null;
              serviceConfig = {
                ExecStart = "%h/.local/bin/browse serve";
                Restart = "always";
                RestartSec = 2;
              };
            };
          };
        };

        services.opencode = mkIf cfg.server.enable {
          description = "OpenCode API and web server";
          # It runs the agents' sessions: a system switch must not cut them. A new version runs after
          # `systemctl restart opencode` or the next boot.
          restartIfChanged = false;
          wantedBy = ["multi-user.target"];
          after = ["network-online.target"];
          wants = ["network-online.target"];
          environment = {
            HOME = config.homeDirectory;
            PATH = lib.mkForce "/run/wrappers/bin:${config.homeDirectory}/.local/bin:/run/current-system/sw/bin";
          };
          serviceConfig = {
            User = config.userName;
            Group = "users";
            WorkingDirectory = config.homeDirectory;
            ExecStart = opencodeServer;
            LoadCredential = "password:${cfg.server.passwordFile}";
            Restart = "on-failure";
            RestartSec = 5;
          };
        };
      };
    };
  };
}
