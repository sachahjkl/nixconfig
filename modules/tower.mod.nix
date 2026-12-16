{inputs, ...}: {
  flake.nixosModules.tower = {pkgs, ...}: {
    environment.systemPackages = [
      inputs.tower.packages.${pkgs.stdenv.hostPlatform.system}.default
    ];
  };
}
