{
  config,
  lib,
  pkgs,
  ...
}: let
  user = config.system.primaryUser;
  version = "5.1.26";
  image = pkgs.fetchurl {
    url = "https://dl.strem.io/stremio-shell-macos/v${version}/Stremio_arm64.dmg";
    hash = "sha256-+FKG8khW541xYOtJPm6GmUhxl5oQvAKqVUcMiTNG+7Q=";
  };
  install = pkgs.writeShellScript "install-stremio" ''
    set -eu
    cd "$HOME"
    mkdir -p Applications
    app=Applications/Stremio.app
    if [[ -e "$app" ]]; then
      /usr/bin/codesign --verify -R '=anchor apple generic and certificate leaf[subject.OU] = "BH62GT22G7" and identifier "com.westbridge.stremio5-mac"' "$app"
      if [[ $(/usr/bin/plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist") == ${version} ]]; then
        exit 0
      fi
    fi
    work=$(/usr/bin/mktemp -d Applications/.stremio.XXXXXXXX)
    mount="$HOME/$work/disk"
    trap '/usr/bin/hdiutil detach "$mount" -quiet || true; /bin/rm -rf "$work"' EXIT
    /usr/bin/hdiutil attach -readonly -nobrowse -noautoopen -mountpoint "$mount" ${image}
    /usr/bin/ditto "$mount/Stremio.app" "$work/Stremio.app"
    /usr/bin/codesign --verify --deep --strict "$work/Stremio.app"
    /usr/sbin/spctl -a -t execute "$work/Stremio.app"
    if [[ -e "$app" ]]; then
      /bin/mv "$app" "$work/previous.app"
    fi
    if ! /bin/mv "$work/Stremio.app" "$app"; then
      /bin/mv "$work/previous.app" "$app"
      exit 1
    fi
  '';
in {
  system.activationScripts.postActivation.text = lib.mkAfter ''
    /usr/bin/sudo -H -u ${lib.escapeShellArg user} ${install}
  '';
}
