_: {
  flake.darwinModules.desktop = {
    lib,
    pkgs,
    ...
  }: let
    workspaces = map toString (lib.range 1 9);
    workspaceKeys = lib.mergeAttrsList (map (number: {
        "ctrl-alt-${number}" = "workspace ${number}";
        "ctrl-alt-shift-${number}" = "move-node-to-workspace ${number}";
      })
      workspaces);
    # Keep the upstream app signature for macOS Accessibility permissions.
    aerospace = pkgs.runCommand "aerospace-${pkgs.aerospace.version}" {} ''
      mkdir -p "$out/Applications"
      cp -R ${pkgs.aerospace.src}/AeroSpace.app "$out/Applications/"
      ln -s ${pkgs.aerospace}/bin "$out/bin"
    '';
  in {
    imports = [./status-bar-darwin.nix];
    environment.systemPackages = [pkgs.stats pkgs.tutanota-desktop];
    launchd.user.agents.stats.serviceConfig = {
      ProgramArguments = ["/usr/bin/open" "-g" "${pkgs.stats}/Applications/Stats.app"];
      RunAtLoad = true;
    };
    services.jankyborders = {
      enable = true;
      package = pkgs.jankyborders.overrideAttrs (old: {
        patches = (old.patches or []) ++ [./jankyborders-titles.patch];
        NIX_LDFLAGS = "-framework CoreText";
      });
      style = "square";
      width = 2.0;
      hidpi = true;
      active_color = "0xff4c7899";
      inactive_color = "0xff333333";
    };
    services.aerospace = {
      enable = true;
      package = aerospace;
      settings = {
        config-version = 2;
        persistent-workspaces = workspaces;
        on-focused-monitor-changed = [];
        gaps = {
          inner = {
            horizontal = 4;
            vertical = 22;
          };
          outer = {
            left = 2;
            right = 2;
            top = 20;
            bottom = 24;
          };
        };
        on-window-detected = [
          {
            "if".app-id = "org.keepassxc.keepassxc";
            run = "layout floating";
          }
        ];
        mode.main.binding =
          workspaceKeys
          // {
            ctrl-alt-enter = "exec-and-forget /run/current-system/sw/bin/rex-terminal";
            ctrl-alt-p = "exec-and-forget /usr/bin/open -b org.keepassxc.keepassxc";
            ctrl-alt-t = "exec-and-forget /usr/bin/open -b de.tutao.tutanota";
            ctrl-alt-tab = "workspace-back-and-forth";
            ctrl-alt-h = "focus left";
            ctrl-alt-j = "focus down";
            ctrl-alt-k = "focus up";
            ctrl-alt-l = "focus right";
            ctrl-alt-shift-h = "move left";
            ctrl-alt-shift-j = "move down";
            ctrl-alt-shift-k = "move up";
            ctrl-alt-shift-l = "move right";
            ctrl-alt-f = "fullscreen";
            ctrl-alt-shift-space = "layout floating tiling";
            ctrl-alt-e = "layout tiles horizontal vertical";
          };
      };
    };
  };
}
