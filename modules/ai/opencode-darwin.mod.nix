_: {
  flake.darwinModules.opencode = {pkgs, ...}: let
    version = "2.7.0";
    desktop = import ./darwin-app.nix {inherit pkgs;} {
      name = "OpenCode";
      inherit version;
      url = "https://github.com/anomalyco/opencode/releases/download/v${version}/opencode-desktop-mac-arm64.dmg";
      hash = "sha256-EyBvAYSMxyuWXRn3/5MHcFOzTaEoyjM2Y3yZzcvzerE=";
      commands.opencode = "Resources/opencode-cli";
    };
  in {
    environment.systemPackages = [desktop];
  };
}
