{rex}: {
  config,
  lib,
  pkgs,
  ...
}: let
  cli = rex.packages.${pkgs.stdenv.hostPlatform.system}.rex;
  app = pkgs.stdenvNoCC.mkDerivation rec {
    pname = "rex-app";
    version = "1.0.2-2522";
    src = pkgs.fetchurl {
      url = "https://dl.superlogical.com/public/rex-app/stable/Rex-${version}.dmg";
      hash = "sha256-PaYTcPZx25odogBC5N58baJo9bFQWD9DI1iiWbfkgh0=";
    };
    nativeBuildInputs = [pkgs.undmg];
    sourceRoot = "Rex.app";
    # Preserve the upstream signatures, including the embedded server.
    dontFixup = true;
    installPhase = ''
      mkdir -p "$out/Applications"
      cp -R . "$out/Applications/Rex.app"
    '';
  };
  terminal = pkgs.writeShellScriptBin "rex-terminal" ''
    exec ${cli}/bin/rex app "''${1:-$PWD}"
  '';
  terminfo = pkgs.writeShellScript "install-rex-terminfo" ''
    set -eu
    entry="$HOME/.terminfo/78/xterm-rex"
    if [[ ! -e "$entry" && ! -L "$entry" ]]; then
      /bin/mkdir -p "$HOME/.terminfo/78"
      /bin/ln -s /run/current-system/sw/share/terminfo/78/xterm-rex "$entry"
    fi
  '';
in {
  system.build.rexTerminfo = terminfo;
  system.activationScripts.postActivation.text = lib.mkAfter ''
    /usr/bin/sudo -H -u ${lib.escapeShellArg config.system.primaryUser} -- ${terminfo}
  '';
  environment = {
    systemPackages = [app cli terminal];
    variables = {
      REX_APP = "/Applications/Nix Apps/Rex.app";
      TERMINAL = "rex-terminal";
    };
  };
  programs.ssh.extraConfig = ''
    Include ${cli}/share/rex/ssh_config.d/50-rex.conf
  '';
}
