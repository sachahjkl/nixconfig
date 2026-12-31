_: {
  flake.nixosModules.gaming = {
    config,
    lib,
    options,
    pkgs,
    ...
  }: let
    cfg = config.gaming;
    sunshine = cfg.streaming.sunshine;
    cudaSunshine = pkgs.sunshine.override {
      cudaSupport = true;
      inherit (pkgs) cudaPackages;
    };
    hasPersistDirs = lib.hasAttrByPath ["persist" "user" "directories"] options;
    boolDefault = default:
      lib.mkOption {
        type = lib.types.bool;
        inherit default;
      };
  in {
    options.gaming = {
      steam = {
        enable = boolDefault true;
        gamescopeSession.enable = boolDefault false;
        remotePlay.openFirewall = boolDefault true;
        dedicatedServer.openFirewall = boolDefault true;
      };

      heroic.enable = boolDefault false;

      vinegar.enable = boolDefault true;

      mangohud.enable = boolDefault true;

      streaming = {
        moonlight.enable = boolDefault true;

        sunshine = {
          enable = boolDefault false;
          autoStart = boolDefault true;
          openFirewall = boolDefault true;
          capSysAdmin = boolDefault true;
          cudaSupport = boolDefault false;
          virtualOutput = lib.mkOption {
            type = lib.types.nullOr (lib.types.strMatching "[a-zA-Z0-9-]{1,64}");
            default = null;
            description = "Name of the ShojiWM output that Sunshine leases for NVENC streams.";
          };
        };
      };
    };

    config = lib.mkMerge [
      (lib.mkIf cfg.steam.enable {
        programs.steam = {
          enable = true;
          remotePlay.openFirewall = cfg.steam.remotePlay.openFirewall;
          dedicatedServer.openFirewall = cfg.steam.dedicatedServer.openFirewall;
          gamescopeSession.enable = cfg.steam.gamescopeSession.enable;
        };
      })

      (lib.mkIf cfg.heroic.enable {
        environment.systemPackages = [pkgs.heroic];
      })

      (lib.optionalAttrs hasPersistDirs {
        persist.user.directories = lib.mkIf cfg.heroic.enable [".config/heroic"];
      })

      (lib.mkIf cfg.vinegar.enable {
        environment.systemPackages = [pkgs.vinegar];
      })

      (lib.mkIf cfg.mangohud.enable {
        environment.systemPackages = [pkgs.mangohud];
      })

      (lib.mkIf cfg.streaming.moonlight.enable {
        environment.systemPackages = [pkgs.moonlight-qt];
      })

      (lib.mkIf sunshine.enable {
        services.sunshine = {
          enable = true;
          inherit (sunshine) autoStart openFirewall;
          capSysAdmin = sunshine.capSysAdmin && sunshine.virtualOutput == null;
          package =
            if sunshine.virtualOutput != null
            then
              cudaSunshine.overrideAttrs (old: {
                patches = (old.patches or []) ++ [./sunshine-lease.patch ./sunshine-nvenc.patch];
                postPatch =
                  (old.postPatch or "")
                  + ''
                    cp ${./sunshine-screencopy.cpp} src/platform/linux/wlgrab.cpp
                  '';
              })
            else if sunshine.cudaSupport
            then cudaSunshine
            else pkgs.sunshine;
        };
      })

      (lib.mkIf (sunshine.enable && sunshine.virtualOutput != null) {
        services.sunshine = {
          settings = {
            origin_web_ui_allowed = "pc";
            capture = "wlr";
            encoder = "nvenc";
            output_name = sunshine.virtualOutput;
          };
          applications.apps = [
            {
              name = "Desktop";
              image-path = "desktop.png";
            }
            {
              name = "Steam Big Picture";
              image-path = "steam.png";
              detached = ["${pkgs.util-linux}/bin/setsid steam steam://open/bigpicture"];
              prep-cmd = [
                {
                  do = "";
                  undo = "${pkgs.util-linux}/bin/setsid steam steam://close/bigpicture";
                }
              ];
            }
          ];
        };
        systemd.user.services.sunshine = {
          environment.SUNSHINE_VIRTUAL_OUTPUT = "1";
          partOf = ["wayland-session@shojiwm.desktop.target"];
          after = ["wayland-session@shojiwm.desktop.target"];
          restartIfChanged = false;
        };
      })
    ];
  };
}
