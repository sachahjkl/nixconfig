{inputs, ...}: {
  # Classeur, the file manager (github:sachahjkl/classeur). Its package
  # installs classeur.desktop (StartupWMClass=classeur, MimeType=inode/directory)
  # and its hicolor icons.
  flake.nixosModules.classeur = {
    lib,
    pkgs,
    ...
  }: let
    classeur = inputs.classeur.packages.${pkgs.stdenv.hostPlatform.system}.default;
  in {
    environment.systemPackages = [
      classeur
      # The thumbnailers classeur asks for PDF and video previews
      # (share/thumbnailers/*.thumbnailer, the freedesktop standard).
      pkgs.papers
      pkgs.ffmpegthumbnailer
    ];
    environment.pathsToLink = ["/share/thumbnailers"];
    xdg.mime.defaultApplications."inode/directory" = lib.mkOverride 90 "classeur.desktop";
    # Browsers call ShowItems directly. Claim the name before Thunar starts.
    systemd.user.services.classeur-file-manager = {
      description = "Show files and folders in Classeur";
      restartIfChanged = false;
      wantedBy = ["graphical-session.target"];
      partOf = ["graphical-session.target"];
      after = ["graphical-session-pre.target"];
      before = ["thunar.service" "xdg-desktop-autostart.target"];
      serviceConfig = {
        Type = "dbus";
        BusName = "org.freedesktop.FileManager1";
        ExecStart = "${classeur}/bin/classeur --file-manager-service";
        Restart = "on-failure";
        KillMode = "process";
      };
    };
  };
}
