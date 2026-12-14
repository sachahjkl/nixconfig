_: {
  flake.nixosModules.keepassSync = {
    config,
    lib,
    pkgs,
    ...
  }: let
    inventory = import ../inventory.nix;
    host = config.networking.hostName;
    server = host == "homelab";
    workstationHosts = ["house-desktop" "house-laptop"];
    personal = server || (builtins.elem host workstationHosts && lib.attrByPath ["services" "keepassSync" "enable"] false config);
    personalPeers = lib.optionals personal (
      lib.remove host (workstationHosts ++ ["homelab"] ++ lib.optional (host != "house-laptop") "pixel-8")
    );
    projectHosts = ["house-desktop" "homelab" "workhorse"];
    project = builtins.elem host projectHosts;
    projectPeers = lib.optionals project (lib.remove host projectHosts);
    peers = lib.unique (personalPeers ++ projectPeers);
    address = name: "tcp://${inventory.${name}.tailnet}:22000";
    home = config.homeDirectory;
    state = "${home}/.local/state/syncthing";
    root =
      if server
      then "/data/Secrets"
      else "${home}/Documents";
    folders = lib.optional project "${root}/ProjectSecrets" ++ lib.optional personal "${root}/KeePassXC";
    versioning = lib.mkIf server {
      type = "simple";
      params.keep = "20";
    };
  in {
    config = lib.mkIf (personal || project) {
      systemd.tmpfiles.rules = map (folder: "d ${folder} 0700 ${config.userName} users -") folders;
      systemd.services.syncthing = {
        after = ["tailscaled.service"];
        unitConfig.RequiresMountsFor = folders ++ [state];
        serviceConfig.UMask = "0077";
        environment.STNODEFAULTFOLDER = lib.mkIf (!project) "yes";

        # The desktop still serves ProjectSecrets. Remove only the personal share
        # while Syncthing is stopped so it cannot sync before the change applies.
        preStart = lib.mkIf (host == "house-desktop" && !personal) ''
          config_file=${lib.escapeShellArg "${state}/config.xml"}
          folder="/configuration/folder[@id='keepassxc']"
          if [[ ! -e "$config_file" ]]; then
            exit 0
          fi

          count="$(${pkgs.xmlstarlet}/bin/xmlstarlet sel --template --value-of "count($folder)" "$config_file")"
          if [[ "$count" == 0 ]]; then
            exit 0
          fi

          temporary_file="$(mktemp -- "$config_file.XXXXXX")"
          trap 'rm -f -- "$temporary_file"' EXIT
          ${pkgs.xmlstarlet}/bin/xmlstarlet ed -P -d "$folder" "$config_file" > "$temporary_file"
          mv -T -- "$temporary_file" "$config_file"
        '';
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
        overrideFolders = !project;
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
          folders.project-secrets = lib.mkIf project {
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
