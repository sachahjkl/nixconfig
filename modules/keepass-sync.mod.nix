_: {
  flake.nixosModules.keepassSync = {
    config,
    lib,
    ...
  }: let
    inventory = import ../inventory.nix;
    host = config.networking.hostName;
    server = host == "homelab";
    personal = host != "workhorse";
    personalPeers = lib.optionals personal (lib.remove host ["house-desktop" "homelab" "pixel-8"]);
    projectHosts = ["house-desktop" "homelab" "workhorse"];
    projectPeers = lib.remove host projectHosts;
    peers = lib.unique (personalPeers ++ projectPeers);
    address = name: "tcp://${inventory.${name}.tailnet}:22000";
    home = config.homeDirectory;
    state = "${home}/.local/state/syncthing";
    root =
      if server
      then "/data/Secrets"
      else "${home}/Documents";
    folders = ["${root}/ProjectSecrets"] ++ lib.optional personal "${root}/KeePassXC";
    versioning = lib.mkIf server {
      type = "simple";
      params.keep = "20";
    };
  in {
    config = lib.mkIf (builtins.elem host projectHosts) {
      systemd.tmpfiles.rules = map (folder: "d ${folder} 0700 ${config.userName} users -") folders;
      systemd.services.syncthing = {
        after = ["tailscaled.service"];
        unitConfig.RequiresMountsFor = folders ++ [state];
        serviceConfig.UMask = "0077";
      };
      services.syncthing = {
        enable = true;
        user = config.userName;
        group = "users";
        dataDir = state;
        configDir = state;
        guiAddress =
          if host != "house-desktop"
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
          folders.keepassxc = lib.mkIf personal {
            path = "${root}/KeePassXC";
            label = "KeePassXC";
            devices = personalPeers;
            inherit versioning;
          };
          folders.project-secrets = {
            path = "${root}/ProjectSecrets";
            label = "Project secrets";
            devices = projectPeers;
            inherit versioning;
          };
        };
      };
    };
  };
}
