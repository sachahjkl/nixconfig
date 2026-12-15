_: {
  # Flatpak with Flathub and its store, Bazaar, for every account of the machine.
  flake.nixosModules.flatpak = {pkgs, ...}: {
    services.flatpak.enable = true;

    environment = {
      systemPackages = [pkgs.bazaar];
      # Flatpak adds this remote, with its signing key, at its first use: no
      # command to run by hand, and no network needed at activation.
      etc."flatpak/remotes.d/flathub.flatpakrepo".source = ./flathub.flatpakrepo;
    };

    persist = {
      system.directories = ["/var/lib/flatpak"];
      user.directories = [".local/share/flatpak"];
    };
  };
}
