{
  inputs,
  self,
  ...
}: {
  flake.darwinModules.opencode = {
    config,
    lib,
    pkgs,
    ...
  }: let
    version = "2.7.0";
    desktop = import ./darwin-app.nix {inherit pkgs;} {
      name = "OpenCode";
      inherit version;
      url = "https://github.com/anomalyco/opencode/releases/download/v${version}/opencode-desktop-mac-arm64.dmg";
      hash = "sha256-EyBvAYSMxyuWXRn3/5MHcFOzTaEoyjM2Y3yZzcvzerE=";
      commands.opencode = "Resources/opencode-cli";
    };
    user = config.system.primaryUser;
    homeDirectory = config.users.users.${user}.home;
    extensions = "${homeDirectory}/.local/share/opencode/nix-extensions";
    skills = pkgs.linkFarm "opencode-skills" (import ./skill-sources.nix {inherit inputs lib;});
    # The upstream package only builds on Linux. These two plugins use the
    # runtime bundled with OpenCode and need no native dependencies.
    plugins = pkgs.runCommand "opencode-mail-plugins" {} ''
      for name in session-mail mail-tui; do
        mkdir -p "$out/$name"
        for file in ${inputs.opencode-plugins}/src/"$name"/*.ts; do
          case "$file" in *.test.ts) continue ;; esac
          cp "$file" "$out/$name/"
        done
      done
    '';
    inherit (self.lib.opencode) mkOpenCodeAgents mkOpenCodeCliConfig defaultSettings;
    defaults = pkgs.writeText "opencode-defaults.json" (builtins.toJSON (
      removeAttrs (defaultSettings homeDirectory) ["permissions"]
      // {
        "$schema" = "https://opencode.ai/config.json";
        plugins = ["${extensions}/plugins/session-mail"];
      }
    ));
    cli = mkOpenCodeCliConfig {
      inherit pkgs homeDirectory;
      settings.plugins = ["${extensions}/plugins/mail-tui"];
    };
    profile = pkgs.writeShellScript "opencode-profile" ''
      set -eu
      umask 077
      dir="$HOME/.config/opencode"
      ext="$HOME/.local/share/opencode/nix-extensions"
      mkdir -p "$dir" "$ext"
      link() {
        if [[ -e "$2" && ! -L "$2" ]]; then
          echo "Keeping existing $2" >&2
          return
        fi
        ${pkgs.coreutils}/bin/ln -sfnT "$1" "$2"
      }
      link ${skills} "$ext/skills"
      link ${plugins} "$ext/plugins"
      link ${mkOpenCodeAgents pkgs} "$dir/AGENTS.md"
      if [[ ! -e "$dir/cli.json" ]]; then
        cat ${cli} > "$dir/cli.json"
      fi

      file="$dir/opencode.jsonc"
      if [[ ! -e "$file" ]]; then
        cat ${defaults} > "$file"
      elif [[ ! -L "$file" ]]; then
        tmp=$(mktemp "$dir/.opencode.XXXXXX")
        trap 'rm -f "$tmp"' EXIT
        if ${pkgs.jq}/bin/jq -e --slurpfile base ${defaults} '
          def append_missing($items): . + ($items - .);
          . as $local | $base[0] * $local
          | if (.skills | type) == "object" then
              .skills.paths = ((.skills.paths // []) | append_missing($base[0].skills))
            else .skills |= append_missing($base[0].skills) end
          | .plugins |= append_missing($base[0].plugins)
        ' "$file" > "$tmp"; then
          cmp -s "$file" "$tmp" || mv "$tmp" "$file"
        else
          echo "Keeping $file: could not merge OpenCode defaults as JSON." >&2
        fi
      fi
    '';
  in {
    environment.systemPackages = [desktop];
    system.build.opencodeProfile = profile;
    system.activationScripts.postActivation.text = lib.mkAfter ''
      /usr/bin/sudo -H -u ${lib.escapeShellArg user} -- ${profile}
    '';
  };
}
