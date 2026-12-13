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
    systemd.user.services.keepassxc-tray = {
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
    systemd.tmpfiles.rules = [
      "C ${config.homeDirectory}/.config/keepassxc/keepassxc.ini 0600 ${config.userName} users - ${initialSettings}"
    ];
    hjem.users.${config.userName} = {
      files."${browser}/NativeMessagingHosts/${manifest}".source = "${pkgs.keepassxc}/etc/chromium/native-messaging-hosts/${manifest}";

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
