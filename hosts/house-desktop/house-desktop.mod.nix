{
  self,
  inputs,
  lib,
  ...
}:
lib.systems.nixosSystem "house-desktop" {
  module = {
    config,
    pkgs,
    ...
  }: let
    browser = ".config/BraveSoftware/Brave-Origin";
    satellite = inputs.xwayland-satellite.packages.${pkgs.stdenv.hostPlatform.system}.default;
    steamDensity = builtins.toJSON (lib.foldl' lib.max 1.0 (map (monitor: monitor.scale) config.display.monitors));
    manifest = "org.keepassxc.keepassxc_browser.json";
    rexDisplayDirectory = "rex-display";
    displayVariables = ["DISPLAY" "WAYLAND_DISPLAY" "XAUTHORITY"];
    displayEnvironment = lib.concatMapStringsSep " " (name: "\"\${${name}-}\"") displayVariables;
    displayJson = lib.concatMapStringsSep ", " (name: ".${name} // \"\"") displayVariables;
    setOption = option: "${pkgs.crudini}/bin/crudini --set %h/.config/keepassxc/keepassxc.ini ${option}";
    initialSettings = pkgs.writeText "keepassxc.ini" ''
      [Browser]
      Enabled=true
      UpdateBinaryPath=false
    '';
  in {
    imports = [
      self.diskoConfigurations.house-desktop
      self.nixosModules.workstation
      self.nixosModules.keepassSync
      self.nixosModules.hyprland
      self.nixosModules.papier
      self.nixosModules.feuille
      self.nixosModules.ardoise
      self.nixosModules.galerie
      self.nixosModules.plume
      self.nixosModules.socle
      self.nixosModules.remoteDesktop
      self.nixosModules.bootvine
      self.nixosModules.shojiwm
      self.nixosModules.gaming
      self.nixosModules.mt7927
      self.nixosModules.house-desktop-hardware
    ];

    environment.systemPackages = [pkgs.stremio-linux-shell];
    persist.user.directories = [
      ".config/keepassxc"
      ".local/share/stremio"
    ];
    systemd = {
      user.services.keepassxc-tray = {
        description = "Keep KeePassXC available in the system tray";
        wantedBy = ["graphical-session.target"];
        partOf = ["graphical-session.target"];
        after = ["graphical-session.target"];
        unitConfig.ConditionUser = config.userName;
        serviceConfig = {
          UMask = "0077";
          ExecStartPre = map setOption [
            "GUI ShowTrayIcon true"
            "GUI MinimizeOnStartup true"
            "GUI MinimizeToTray true"
            "GUI MinimizeOnClose true"
            "SSHAgent Enabled false"
            "FdoSecrets Enabled false"
          ];
          ExecStart = "${pkgs.keepassxc}/bin/keepassxc --minimized";
        };
      };
      user.services.rex-display = {
        description = "Publish local display settings for Rex shells";
        wantedBy = ["graphical-session.target"];
        partOf = ["graphical-session.target"];
        after = ["graphical-session.target"];
        requisite = ["graphical-session.target"];
        unitConfig.ConditionUser = config.userName;
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          RuntimeDirectory = rexDisplayDirectory;
          RuntimeDirectoryMode = "0700";
          UMask = "0077";
          TimeoutStartSec = "10s";
        };
        script = ''
          publish() {
            ${lib.getExe' pkgs.coreutils "mv"} -T -- "$RUNTIME_DIRECTORY/display.new" "$RUNTIME_DIRECTORY/display"
          }

          printf '%s\0' ${displayEnvironment} > "$RUNTIME_DIRECTORY/display.new"
          publish

          # ShojiWM can announce Xwayland after UWSM sees Wayland and starts the target.
          if [[ "$XDG_CURRENT_DESKTOP" == ShojiWM && -n "$WAYLAND_DISPLAY" && -z "$DISPLAY" ]]; then
            for attempt in {1..20}; do
              if ${lib.getExe' pkgs.systemd "systemctl"} --user show-environment -o json \
                  | ${lib.getExe pkgs.jq} --exit-status --raw-output0 'select((.DISPLAY // "") != "") | ${displayJson}' \
                  > "$RUNTIME_DIRECTORY/display.new"; then
                publish
                break
              fi
              ${lib.getExe' pkgs.coreutils "sleep"} 0.25
            done
            ${lib.getExe' pkgs.coreutils "rm"} -f -- "$RUNTIME_DIRECTORY/display.new"
          fi
        '';
      };
      tmpfiles.rules = [
        "C ${config.homeDirectory}/.config/keepassxc/keepassxc.ini 0600 ${config.userName} users - ${initialSettings}"
      ];
    };
    hjem.users.${config.userName} = {
      files."${browser}/NativeMessagingHosts/${manifest}".source = "${pkgs.keepassxc}/etc/chromium/native-messaging-hosts/${manifest}";

      rum.programs.fish.earlyConfigFiles.rex-display = ''
        if not status is-interactive; or test "$TERM_PROGRAM" != rex; or test -z "$REX_BLOCK"; or test -z "$XDG_RUNTIME_DIR"
            return
        end
        if set --query SSH_CONNECTION; or set --query SSH_CLIENT; or set --query SSH_TTY
            return
        end

        function __rex_refresh_display --on-event fish_preexec
            # An explicit display selects the endpoint for the whole command.
            set --local use_snapshot 1
            for name in DISPLAY WAYLAND_DISPLAY
                set --local previous __rex_display_$name
                if set --query $name; and not contains -- "$$name" $$previous
                    set use_snapshot 0
                    break
                end
            end

            set --local values
            set --local file "$XDG_RUNTIME_DIR/${rexDisplayDirectory}/display"
            if test $use_snapshot = 1; and test -f "$file"
                set values (string split0 2>/dev/null < "$file")
                if test (count $values) -ne ${toString (builtins.length displayVariables)}
                    set values
                end
            end

            for name in ${lib.concatStringsSep " " displayVariables}
                set --local value "$values[1]"
                set --erase values[1]
                set --local previous __rex_display_$name
                if set --query $name; and not contains -- "$$name" $$previous
                    set --erase --global $previous
                    continue
                end

                if test -n "$value"
                    if test "$value" != "$$name"
                        set --global --export $name "$value"
                        # A nested Fish must also know which values came from the snapshot.
                        set --global --export $previous "$value"
                    end
                else if set --query $previous
                    set --erase --global $name $previous
                end
            end
        end

        __rex_refresh_display
      '';

      # Fish's open calls xdg-open. Rex outlives the display it needs.
      rum.programs.fish.functions.xdg-open = ''
        if test -z "$DISPLAY$WAYLAND_DISPLAY$SSH_CONNECTION$SSH_TTY"; and systemctl --user is-active --quiet graphical-session.target
          systemd-run --user --quiet --collect --working-directory="$PWD" -- ${pkgs.xdg-utils}/bin/xdg-open $argv
        else
          command xdg-open $argv
        end
      '';
    };

    # This session over VNC, and an XFCE desktop of its own in a browser:
    # from the local network and Tailscale only.
    remoteDesktop = {
      lanInterfaces = ["enp10s0"];
      wayvnc.enable = true;
      voxl = {
        enable = true;
        hostNames = ["house-desktop" "house-desktop.panthera-python.ts.net"];
      };
    };

    rex.server.enable = true;
    users.users.${config.userName}.uid = 1000;

    gaming.steam.gamescopeSession.enable = true;
    programs.steam.package = pkgs.steam.override {
      extraEnv.STEAM_FORCE_DESKTOPUI_SCALING = steamDensity;
    };
    gaming.streaming.sunshine = {
      enable = true;
      autoStart = false;
      cudaSupport = true;
    };
    programs.corectrl.enable = true;

    services = {
      # scx_lavd gives priority to latency-sensitive tasks, such as games,
      # the compositor, and audio, when background work loads the CPU.
      scx-loader = {
        enable = true;
        config.default_sched = "scx_lavd";
      };

      # The ShojiWM session (shojiwm-desktop's module), from the checkout, and
      # its log-on screen.
      shojiwm-desktop = {
        enable = true;
        environment = {
          SHOJI_XWAYLAND_SATELLITE_PATH = lib.getExe satellite;
          XWAYLAND_SATELLITE_CLIENT_SCALE = "steam:${steamDensity}";
        };
        checkout = "${config.homeDirectory}/Projects/shojiwm-desktop";
      };
      shojiwm-desktop-greeter = {
        enable = true;
        mainScreen = "HDMI-A-1";
        defaultSession = "shojiwm-uwsm";
      };

      xserver.videoDrivers = ["nvidia"];
    };

    # This machine is faster than homelab, and homelab runs other services.
    # Build locally instead of on the homelab build machine from the workstation module.
    nix.distributedBuilds = false;

    terminal.default = "ardoise";
    # kitty at hand too, configured like the default one.
    terminal.kitty.enable = true;

    display = {
      monitors = [
        {
          output = "DP-2";
          mode = "2560x1440@180";
          position = "0x0";
          scale = 1.25;
        }
        {
          output = "HDMI-A-1";
          mode = "3840x2160@60";
          position = "2048x0";
          scale = 1.875;
          colorManagement = "srgb";
          hdr = false;
        }
      ];
    };

    hyprland = {
      numLock.defaultState = true;
    };

    boot.kernelParams = [
      "nvidia_drm.fbdev=1"
      # The LG loses the signal when the console starts it directly in 4K,
      # because HDMI 2.0 scrambling fails this early. Start the console in
      # 1080p. Hyprland then sets 4K, and this change works.
      "video=HDMI-A-1:1920x1080@60"
    ];
  };
}
