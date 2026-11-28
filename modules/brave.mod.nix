_: {
  flake.nixosModules.brave = {
    config,
    lib,
    pkgs,
    ...
  }: let
    cfg = config.apps.brave;
  in {
    options.apps.brave = {
      enable = lib.mkEnableOption "Brave browser";
      passwordStore = lib.mkOption {
        type = lib.types.enum ["gnome-libsecret" "basic"];
        default = "gnome-libsecret";
        description = ''
          Where Brave keeps the key of its encrypted profile data (cookies, logins). gnome-libsecret keeps
          it in the desktop keyring, so the data survives a change of desktop session. basic keeps it in
          the profile: a host where no one unlocks a keyring at boot, such as a server, still opens the profile.
        '';
      };
    };

    config = lib.mkIf cfg.enable {
      environment.systemPackages = [
        (pkgs.brave.override {
          commandLineArgs = "--password-store=${cfg.passwordStore}";
        })
      ];
      # The default browser.
      xdg.mime.defaultApplications = lib.genAttrs [
        "application/xhtml+xml"
        "text/html"
        "x-scheme-handler/chrome"
        "x-scheme-handler/http"
        "x-scheme-handler/https"
      ] (_: "brave-browser.desktop");

      persist.user.directories = [".config/BraveSoftware"];
    };
  };
}
