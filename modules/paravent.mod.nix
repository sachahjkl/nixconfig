{
  inputs,
  self,
  ...
}: {
  # Add this system's programs, screens and persistent files to the Paravent session.
  flake.nixosModules.paravent = {
    config,
    lib,
    pkgs,
    ...
  }: let
    inherit (pkgs.stdenv.hostPlatform) system;
    hokum = inputs.hokum.packages.${system}.default;
    # Hokum's package also carries a D-Bus activation file for
    # org.freedesktop.Notifications, which would race dunst's in Hyprland:
    # only the command and the launcher are installed.
    hokumCommand = pkgs.runCommand "hokum-command" {} ''
      mkdir -p "$out/bin" "$out/share/applications"
      ln -s ${lib.getExe hokum} "$out/bin/hokum"
      ln -s ${hokum}/share/applications/hokum.desktop "$out/share/applications/hokum.desktop"
    '';

    # The screens, `name,mode,position,scale` separated by `;`, read by
    # src/index.tsx in Paravent. The value holds no quotes: the session
    # environment files do not escape them.
    monitors = builtins.filter (monitor: monitor.output != "") config.display.monitors;
    outputRules = lib.concatMapStringsSep ";" (monitor: "${monitor.output},${monitor.mode},${monitor.position},${toString monitor.scale}") monitors;
    greeter = config.services.paravent-greeter;
  in {
    imports = [
      inputs.paravent.nixosModules.default
      self.nixosModules.ardoise
      self.nixosModules.classeur
      self.nixosModules.display
      self.nixosModules.feuille
      self.nixosModules.galerie
      self.nixosModules.papier
      self.nixosModules.plume
      self.nixosModules.socle
      self.nixosModules.tower
    ];

    config = lib.mkIf config.services.paravent.enable {
      services = {
        paravent = {
          users = [config.userName];
          environment = {
            PARAVENT_OUTPUTS = outputRules;
            # The terminal the keys and the desktop open: the system's own.
            PARAVENT_TERMINAL = lib.attrByPath ["terminal" "command"] "" config;
            # Keys for programs that do not use the GlobalShortcuts portal.
            PARAVENT_KEYS = builtins.toJSON {
              # Ctrl+Shift+ù: Papier, the clipboard's history.
              "Ctrl+Shift+ugrave" = "papier toggle";
            };
          };
        };

        # The log-on screen replaces ly, with the sessions' screens.
        displayManager.ly.enable = lib.mkIf greeter.enable false;
        paravent-greeter = {
          monitors = map (monitor: {inherit (monitor) output mode position scale;}) monitors;
          cursor = {
            package = pkgs.posy-cursors;
            theme = config.theme.cursor;
            size = config.theme.cursorSize;
          };
        };
      };

      environment = {
        systemPackages = [
          pkgs.kitty
          hokumCommand
        ];
      };

      systemd = {
        # Hokum shows the notifications in the Paravent session; dunst keeps
        # them in Hyprland. The service starts with the session, stops a dunst
        # left from a Hyprland session (it holds the name and does not give it
        # up), and takes the name.
        #
        # No Conflicts= with dunst: it works both ways, so the first
        # notification that D-Bus-activated dunst stopped Hokum. dunst does not
        # start in a Paravent session instead.
        user.services.hokum-paravent = {
          description = "Hokum notifications in the Paravent session";
          wantedBy = ["wayland-session@shojiwm.desktop.target"];
          partOf = ["wayland-session@shojiwm.desktop.target"];
          after = ["wayland-session@shojiwm.desktop.target" "dunst.service"];
          serviceConfig = {
            # "-": without dunst installed, the stop fails and that is fine.
            ExecStartPre = "-${pkgs.systemd}/bin/systemctl --user stop dunst.service";
            ExecStart = "${lib.getExe hokum} service --replace";
            Restart = "on-failure";
          };
        };

        # A drop-in on the unit dunst's package installs, as a plain file:
        # dunst does not start in a Paravent session, where Hokum has the
        # notifications.
        packages = [
          (pkgs.writeTextDir "lib/systemd/user/dunst.service.d/paravent.conf" ''
            [Unit]
            ConditionEnvironment=!XDG_CURRENT_DESKTOP=ShojiWM
          '')
        ];
      };

      # The log-on screen keeps the last session chosen in the greeter's
      # home, which the root's tmpfs would lose at each boot. greetd has no
      # automatic log-on of display.autoLoginUser.
      assertions = [
        {
          assertion = !(greeter.enable && config.services.displayManager.autoLogin.enable);
          message = "services.paravent-greeter and display.autoLoginUser do not go together: greetd's log-on screen has no automatic log-on.";
        }
      ];

      persist = {
        # settings.json, beside the links: what the Control Panel, the pins and
        # the notification area change. Hokum's config.kdl too: its theme, its
        # corner, its modules and Do not disturb. Notes: the desktop's sticky
        # notes, one text file each; without it they were gone at each boot.
        user.directories = [".config/shojiwm" ".config/hokum" "Notes"];

        system.directories = lib.mkIf greeter.enable [
          {
            directory = "/var/lib/greeter";
            user = "greeter";
            group = "greeter";
            mode = "0700";
          }
        ];
      };
    };
  };
}
