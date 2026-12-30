{
  config,
  lib,
  pkgs,
  ...
}: let
  version = "12.0.0";
  archive = pkgs.fetchurl {
    url = "https://github.com/PrismLauncher/PrismLauncher/releases/download/${version}/PrismLauncher-macOS-${version}.zip";
    hash = "sha256-s5ZCQEAwpiANOwZKWXWkfD3DK8hj4TVUxGFJp51rgIs=";
  };
  # The JAR signatures live in extended attributes that the store discards.
  install = pkgs.writeShellScript "install-prism" ''
    set -eu
    mkdir -p "$HOME/Applications"
    cd "$HOME/Applications"
    app="Prism Launcher.app"
    requirement='=anchor apple generic and certificate leaf[subject.OU] = "MZM5U2NVNH" and identifier "org.prismlauncher.PrismLauncher"'
    if [[ -e "$app" ]]; then
      /usr/bin/codesign --verify -R "$requirement" "$app"
      if [[ $(/usr/bin/plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist") == ${version} ]]; then
        exit 0
      fi
    fi
    work=$(/usr/bin/mktemp -d .prism.XXXXXXXX)
    trap '/bin/rm -rf "$work"' EXIT
    /usr/bin/ditto -x -k ${archive} "$work"
    /usr/bin/codesign --verify --strict -R "$requirement" "$work/$app"
    /usr/sbin/spctl -a -t execute "$work/$app"
    if [[ -e "$app" ]]; then
      /bin/mv "$app" "$work/previous.app"
    fi
    if ! /bin/mv "$work/$app" "$app"; then
      trap - EXIT
      /bin/mv "$work/previous.app" "$app"
      exit 1
    fi
  '';
in {
  system.build.installPrism = install;
  system.activationScripts.postActivation.text = lib.mkAfter ''
    /usr/bin/sudo -H -u ${lib.escapeShellArg config.system.primaryUser} ${install}
  '';
}
