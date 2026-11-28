{inputs, ...}: {
  # ardoise, the terminal client for Rex (github:sachahjkl/ardoise).
  # Its package installs ardoise.desktop and its hicolor icons.
  flake.nixosModules.ardoise = {pkgs, ...}: {
    environment.systemPackages = [
      inputs.ardoise.packages.${pkgs.stdenv.hostPlatform.system}.default
    ];
  };
}
