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
    steamStream = pkgs.writeShellApplication {
      name = "steam-stream";
      runtimeInputs = [pkgs.coreutils pkgs.gnugrep pkgs.procps pkgs.systemd];
      text = ''
        unit="steam-virtual-display.service"
        steam=/run/current-system/sw/bin/steam
        gamescope=/run/current-system/sw/bin/gamescope

        # Steam forwards launch requests to the existing client, including its display.
        close_idle_client() {
          local pid owned=false
          [[ -r "$HOME/.steam/steam.pid" ]] || return 0
          read -r pid < "$HOME/.steam/steam.pid" || return 0
          [[ "$pid" =~ ^[0-9]+$ && -r /proc/$pid/comm ]] || return 0
          [[ "$(<"/proc/$pid/comm")" == steam ]] || return 0
          if grep -Fq "/$unit" "/proc/$pid/cgroup"; then
            owned=true
          elif [[ $1 == stop ]]; then
            return 0
          fi
          if pgrep -u "$UID" -x reaper >/dev/null; then
            # Reattach to a game that survived a disconnect.
            if "$owned"; then exit 0; fi
            echo "Steam is running a game. Leave it on its current display." >&2
            return 1
          fi
          timeout 20 "$steam" -shutdown
          timeout 20 tail --pid="$pid" -f /dev/null
          if "$owned" && systemctl --user is-active --quiet "$unit"; then
            systemctl --user stop "$unit"
          fi
        }

        case "''${1:-}" in
          stop)
            close_idle_client stop
            exit 0
            ;;
          start)
            width=''${SUNSHINE_CLIENT_WIDTH:?}
            height=''${SUNSHINE_CLIENT_HEIGHT:?}
            fps=''${SUNSHINE_CLIENT_FPS:?}
            for value in "$width" "$height" "$fps"; do
              [[ "$value" =~ ^[1-9][0-9]{0,4}$ ]] || exit 1
            done
            (( width <= 16384 && height <= 16384 && fps <= 1000 )) || exit 1
            ;;
          *) exit 2 ;;
        esac

        [[ -x "$steam" && -x "$gamescope" ]] || exit 1
        close_idle_client start
        if systemctl --user is-active --quiet "$unit"; then
          echo "The previous Gamescope session has not stopped." >&2
          exit 1
        fi
        exec systemd-run --user --collect --unit="$unit" --property=Type=exec \
          --property=PartOf=graphical-session.target \
          "$gamescope" --backend wayland -f -e -S fit \
          -w "$width" -h "$height" -W "$width" -H "$height" -r "$fps" \
          -- "$steam" -gamepadui
      '';
    };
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
              prep-cmd = [
                {
                  do = "${lib.getExe steamStream} start";
                  undo = "${lib.getExe steamStream} stop";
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
