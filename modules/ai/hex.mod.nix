{inputs, ...}: {
  flake.darwinModules.hex = {pkgs, ...}: let
    version = "3.9.1";
    hex = import ./darwin-app.nix {inherit pkgs;} {
      name = "Hex";
      inherit version;
      url = "https://github.com/anomalyco/hex/releases/download/v${version}/hex-${version}-macos-arm64.dmg";
      hash = "sha256-9bi56pkdFKLSPj32E+ofc5g+X1lkJGP6WYoaTE+AEOU=";
      commands.hex = "MacOS/hex";
    };
  in {
    environment.systemPackages = [hex];
    launchd.user.agents.hex.serviceConfig = {
      ProgramArguments = ["/usr/bin/open" "-gj" "/Applications/Nix Apps/Hex.app"];
      RunAtLoad = true;
    };
  };

  flake.nixosModules.hex = {
    config,
    lib,
    options,
    ...
  }: let
    cfg = config.ai.hex;
    hasHomeManager = lib.hasAttrByPath ["home-manager" "users"] options;
    hasPersistDirs = lib.hasAttrByPath ["persist" "user" "directories"] options;
    hasUserName = lib.hasAttrByPath ["userName"] options;
  in {
    options.ai.hex.enable = lib.mkEnableOption "Hex local voice dictation";

    config = lib.mkIf cfg.enable (lib.mkMerge [
      (lib.optionalAttrs (hasHomeManager && hasUserName) {
        home-manager.users.${config.userName} = {
          imports = [inputs.hex.homeManagerModules.hex];
          programs.hex = {
            enable = true;
            autostart = true;
            installModel = true;
          };
        };
      })

      (lib.optionalAttrs hasPersistDirs {
        persist.user.directories = [
          ".local/share/hex"
        ];
      })
    ]);
  };
}
