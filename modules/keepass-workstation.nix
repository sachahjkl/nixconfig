{
  config,
  lib,
  pkgs,
  ...
}: let
  browser = import ./keepass-browser.nix {inherit pkgs;};
  setOption = option: "${pkgs.crudini}/bin/crudini --set %h/.config/keepassxc/keepassxc.ini ${option}";
in {
  options.services.keepassSync.enable = lib.mkEnableOption "personal KeePassXC sync and desktop integration";

  config = lib.mkIf config.services.keepassSync.enable {
    persist.user.directories = [".config/keepassxc"];

    systemd = {
      user.services.keepassxc-tray = {
        description = "Keep KeePassXC available in the system tray";
        wantedBy = ["graphical-session.target"];
        partOf = ["graphical-session.target"];
        after = ["graphical-session.target"];
        unitConfig.ConditionUser = config.userName;
        serviceConfig = {
          UMask = "0077";
          ExecStartPre = map setOption [
            "GUI ShowTrayIcon true"
            "GUI MinimizeOnStartup true"
            "GUI MinimizeToTray true"
            "GUI MinimizeOnClose true"
            "SSHAgent Enabled false"
            "FdoSecrets Enabled false"
          ];
          ExecStart = "${pkgs.keepassxc}/bin/keepassxc --minimized";
        };
      };
      tmpfiles.rules = [
        "C ${config.homeDirectory}/.config/keepassxc/keepassxc.ini 0600 ${config.userName} users - ${browser.initialSettings}"
      ];
    };
    hjem.users.${config.userName}.files.".config/${browser.directory}/${browser.name}".source = browser.source;
  };
}
