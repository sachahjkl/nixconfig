_: {
  flake.darwinModules.keepassBrowser = {
    config,
    lib,
    pkgs,
    ...
  }: let
    browser = import ./keepass-browser.nix {inherit pkgs;};
    install = pkgs.writeShellScript "keepass-browser" ''
      set -eu
      umask 077
      support="$HOME/Library/Application Support"
      settings="$support/KeePassXC/keepassxc.ini"
      hosts="$support/${browser.directory}"
      manifest="$hosts/${browser.name}"
      mkdir -p "$hosts" "$support/KeePassXC"
      if [[ ! -e "$settings" && ! -L "$settings" ]]; then
        cat ${browser.initialSettings} > "$settings"
      fi
      if [[ -e "$manifest" && ! -L "$manifest" ]]; then
        echo "Keeping existing browser manifest: $manifest" >&2
        exit 0
      fi
      test -r ${browser.source}
      ${pkgs.coreutils}/bin/ln -sfnT ${browser.source} "$manifest"
    '';
  in {
    environment.systemPackages = [
      pkgs.keepassxc
      (pkgs.callPackage ./keepassium-darwin.nix {})
    ];
    launchd.user.agents.keepassxc.serviceConfig = {
      ProgramArguments = [
        "/usr/bin/open"
        "-gj"
        "${pkgs.keepassxc}/Applications/KeePassXC.app"
        "--args"
        "--minimized"
      ];
      RunAtLoad = true;
    };
    system.build.keepassBrowser = install;
    system.activationScripts.postActivation.text = lib.mkAfter ''
      /usr/bin/sudo -H -u ${lib.escapeShellArg config.system.primaryUser} -- ${install}
    '';
  };
}
