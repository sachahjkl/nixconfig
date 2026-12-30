_: {
  flake.darwinModules.keepassSync = import ./syncthing/darwin.nix;

  flake.nixosModules.keepassSync = {
    config,
    lib,
    pkgs,
    ...
  }: let
    host = config.networking.hostName;
    shared = import ./syncthing/shared.nix {inherit host lib;};
    inherit (shared) server personalFolder;
    personal = server || (builtins.elem host shared.workstations && lib.attrByPath ["services" "keepassSync" "enable"] false config);
    personalPeers = lib.optionals personal personalFolder.devices;
    projectHosts = ["house-desktop" "homelab" "workhorse"];
    project = builtins.elem host projectHosts;
    projectPeers = lib.optionals project (lib.remove host projectHosts);
    peers = lib.unique (personalPeers ++ projectPeers);
    home = config.homeDirectory;
    state = "${home}/.local/state/syncthing";
    root =
      if server
      then "/data/Secrets"
      else "${home}/Documents";
    folders = lib.optional project "${root}/ProjectSecrets" ++ lib.optional personal "${root}/${personalFolder.label}";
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
          folder="/configuration/folder[@id='${personalFolder.id}']"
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
          else shared.guiAddress;
        openDefaultPorts = false;
        overrideDevices = false;
        overrideFolders = !project;
        settings = {
          options = shared.options // {listenAddresses = [shared.listenAddress];};
          devices = lib.genAttrs peers shared.device;
          folders.${personalFolder.id} = lib.mkIf personal {
            path = "${root}/${personalFolder.label}";
            inherit (personalFolder) label;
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
