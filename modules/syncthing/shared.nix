{
  host,
  lib,
}: let
  inventory = import ../../inventory.nix;
  address = name: "tcp://${inventory.${name}.tailnet}:22000";
  workstations = ["house-desktop" "house-laptop"];
  homelabOnly = ["sacha-neo"];
  server = host == "homelab";
  personalPeers =
    if builtins.elem host homelabOnly
    then ["homelab"]
    else
      lib.remove host (
        workstations
        ++ ["homelab"]
        ++ lib.optional (host != "house-laptop") "pixel-8"
        ++ lib.optionals server homelabOnly
      );
in {
  inherit server workstations;
  localID = inventory.${host}.syncthingID;
  listenAddress = address host;
  guiAddress = "127.0.0.1:8384";
  device = name: {
    id = inventory.${name}.syncthingID;
    addresses = [(address name)];
  };
  personalFolder = {
    id = "keepassxc";
    label = "KeePassXC";
    devices = personalPeers;
  };
  options = {
    localAnnounceEnabled = false;
    globalAnnounceEnabled = false;
    relaysEnabled = false;
    natEnabled = false;
    urAccepted = -1;
  };
}
