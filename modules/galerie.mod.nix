{inputs, ...}: {
  # galerie, the image viewer (github:sachahjkl/galerie): a folder at a glance, each
  # picture large and sharp, its details beside it. Its package installs
  # galerie.desktop and its hicolor icons.
  flake.nixosModules.galerie = {
    lib,
    pkgs,
    ...
  }: {
    environment.systemPackages = [
      inputs.galerie.packages.${pkgs.stdenv.hostPlatform.system}.default
    ];
    # A host with galerie opens its image formats with it; gThumb (mimeapps)
    # stays the fallback for formats galerie does not read yet (AVIF, HEIC, TIFF).
    xdg.mime.defaultApplications = lib.genAttrs [
      "image/bmp"
      "image/gif"
      "image/jpeg"
      "image/png"
      "image/svg+xml"
      "image/webp"
    ] (_: lib.mkOverride 90 "galerie.desktop");
  };
}
