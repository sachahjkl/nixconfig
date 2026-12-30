{
  config,
  lib,
  pkgs,
  ...
}: let
  user = lib.escapeShellArg config.system.primaryUser;
  gestures = config.system.defaults.trackpad;
  app = pkgs.stdenvNoCC.mkDerivation rec {
    pname = "alt-tab-macos";
    version = "11.12.0";
    src = pkgs.fetchurl {
      url = "https://github.com/lwouis/alt-tab-macos/releases/download/v${version}/AltTab-${version}.zip";
      hash = "sha256-nfMACtTkIyZ8Mgf3zuUfTQmxNibREjGulXjctgne8m4=";
    };
    nativeBuildInputs = [pkgs.unzip];
    sourceRoot = "AltTab.app";
    # Keep the upstream code signature intact.
    dontFixup = true;
    installPhase = ''
      mkdir -p "$out/Applications"
      cp -R . "$out/Applications/AltTab.app"
    '';
  };
in {
  environment.systemPackages = [app];
  system.defaults = {
    CustomUserPreferences."com.lwouis.alt-tab-macos" = {
      nextWindowGesture = "3";
      appearanceStyle = "0";
      shortcutStyle = "0";
      updatePolicy = "0";
      startAtLogin = "false";
    };
    trackpad = {
      TrackpadThreeFingerHorizSwipeGesture = 2;
      TrackpadFourFingerHorizSwipeGesture = 0;
    };
  };
  # The Dock also reads per-host gesture settings outside the trackpad domains.
  system.activationScripts.preActivation.text = lib.mkAfter ''
    launchctl asuser "$(id -u ${user})" sudo -H -u ${user} /usr/bin/defaults -currentHost write -g com.apple.trackpad.threeFingerHorizSwipeGesture -int ${toString gestures.TrackpadThreeFingerHorizSwipeGesture}
    launchctl asuser "$(id -u ${user})" sudo -H -u ${user} /usr/bin/defaults -currentHost write -g com.apple.trackpad.fourFingerHorizSwipeGesture -int ${toString gestures.TrackpadFourFingerHorizSwipeGesture}
  '';
  launchd.user.agents.alttab.serviceConfig = {
    ProgramArguments = ["/usr/bin/open" "-g" "/Applications/Nix Apps/AltTab.app"];
    RunAtLoad = true;
  };
}
