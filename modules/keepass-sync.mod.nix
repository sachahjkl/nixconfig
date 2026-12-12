_: {
  flake.nixosModules.keepassSync = {
    config,
    lib,
    ...
  }: let
    inventory = import ../inventory.nix;
    host = config.networking.hostName;
    server = host == "homelab";
    peers = lib.remove host ["house-desktop" "homelab" "pixel-8"];
    address = name: "tcp://${inventory.${name}.tailnet}:22000";
    home = config.homeDirectory;
    state = "${home}/.local/state/syncthing";
    folder =
      if server
      then "/data/Secrets/KeePassXC"
      else "${home}/Documents/KeePassXC";
  in {
    config = lib.mkIf (builtins.elem host ["house-desktop" "homelab"]) {
      systemd.tmpfiles.rules = ["d ${folder} 0700 ${config.userName} users -"];
      systemd.services.syncthing = {
        after = ["tailscaled.service"];
        unitConfig.RequiresMountsFor = [folder state];
        serviceConfig.UMask = "0077";
      };
      services.syncthing = {
        enable = true;
        user = config.userName;
        group = "users";
        dataDir = state;
        configDir = state;
        guiAddress =
          if server
          then "unix://${state}/gui.sock"
          else "127.0.0.1:8384";
        openDefaultPorts = false;
        overrideDevices = false;
        overrideFolders = false;
        settings = {
          options = {
            listenAddresses = [(address host)];
            localAnnounceEnabled = false;
            globalAnnounceEnabled = false;
            relaysEnabled = false;
            natEnabled = false;
            urAccepted = -1;
          };
          devices = lib.genAttrs peers (peer: {
            id = inventory.${peer}.syncthingID;
            addresses = [(address peer)];
          });
          folders.keepassxc = {
            path = folder;
            label = "KeePassXC";
            devices = peers;
            versioning = lib.mkIf server {
              type = "simple";
              params.keep = "20";
            };
          };
        };
      };
    };
  };
}
