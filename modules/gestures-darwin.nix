{
  config,
  lib,
  pkgs,
  ...
}: let
  user = lib.escapeShellArg config.system.primaryUser;
  gestures = config.system.defaults.trackpad;
  app = pkgs.stdenvNoCC.mkDerivation rec {
    pname = "opengestures";
    version = "1.0.0";
    src = pkgs.fetchurl {
      url = "https://github.com/01wil/OpenGestures/releases/download/v${version}/OpenGestures-${version}.zip";
      hash = "sha256-GeT+Ps+1DO6Ey/zyB9LZyu9a3lhS1FD2dZbEKV7mYPY=";
    };
    nativeBuildInputs = [pkgs.unzip];
    sourceRoot = "OpenGestures.app";
    dontFixup = true;
    installPhase = ''
      mkdir -p "$out/Applications"
      cp -R . "$out/Applications/OpenGestures.app"
    '';
  };
  initialConfig = pkgs.writeText "opengestures.json" (builtins.toJSON {
    version = 2;
    settings = {
      checkForUpdates = false;
      launchAtLogin = false;
    };
    bindings = map (direction: {
      gesture = "swipe.4.${direction}";
      action = {
        type = "keyboardShortcut";
        modifiers = ["cmd"];
        key = "tab";
      };
    }) ["left" "right"];
  });
  start = pkgs.writeShellScript "start-opengestures" ''
    set -eu
    umask 077
    dir="''${XDG_CONFIG_HOME:-$HOME/.config}/opengestures"
    mkdir -p "$dir"
    if [[ ! -e "$dir/config.json" && ! -L "$dir/config.json" ]]; then
      /bin/cp ${initialConfig} "$dir/config.json"
      /bin/chmod 600 "$dir/config.json"
    fi
    exec /usr/bin/open -g "/Applications/Nix Apps/OpenGestures.app"
  '';
in {
  environment.systemPackages = [app];
  system.defaults.trackpad = {
    TrackpadThreeFingerHorizSwipeGesture = 2;
    TrackpadFourFingerHorizSwipeGesture = 0;
  };
  # The Dock also reads per-host gesture settings outside the trackpad domains.
  system.activationScripts.preActivation.text = lib.mkAfter ''
    launchctl asuser "$(id -u ${user})" sudo -H -u ${user} /usr/bin/defaults -currentHost write -g com.apple.trackpad.threeFingerHorizSwipeGesture -int ${toString gestures.TrackpadThreeFingerHorizSwipeGesture}
    launchctl asuser "$(id -u ${user})" sudo -H -u ${user} /usr/bin/defaults -currentHost write -g com.apple.trackpad.fourFingerHorizSwipeGesture -int ${toString gestures.TrackpadFourFingerHorizSwipeGesture}
  '';
  launchd.user.agents.opengestures.serviceConfig = {
    ProgramArguments = ["${start}"];
    RunAtLoad = true;
  };
}
