{
  config,
  lib,
  pkgs,
  ...
}: let
  shared = import ./shared.nix {
    inherit lib;
    host = config.networking.hostName;
  };
  inherit (shared) personalFolder;
  folder = "/configuration/folder[@id='${personalFolder.id}']";
  peerEdits = name: let
    device = shared.device name;
    peer = device.id;
  in ''
    -s "/configuration[not(device[@id='${peer}'])]" -t elem -n device \
    -i '/configuration/device[not(@id)]' -t attr -n id -v '${peer}' \
    -i "/configuration/device[@id='${peer}'][not(@name)]" -t attr -n name -v '${name}' \
    -d "/configuration/device[@id='${peer}']/address" \
    -s "/configuration/device[@id='${peer}']" -t elem -n address -v '${lib.head device.addresses}' \
    -s "${folder}[not(device[@id='${peer}'])]" -t elem -n device \
    -i "${folder}/device[not(@id)]" -t attr -n id -v '${peer}' \
  '';
  optionEdits = lib.concatStrings (lib.mapAttrsToList (name: value: ''
      -u '/configuration/options/${name}' -v ${builtins.toJSON value} \
    '')
    shared.options);
  syncthing = "${pkgs.syncthing}/bin/syncthing";
  start = pkgs.writeShellScript "start-syncthing" ''
    set -eu
    umask 077
    state="$HOME/Library/Application Support/Syncthing"
    export STNODEFAULTFOLDER=yes
    if [[ ! -f "$state/config.xml" ]]; then
      ${syncthing} generate --home="$state"
    fi
    if [[ "$(${syncthing} --home="$state" device-id)" != "${shared.localID}" ]]; then
      echo "Update the Mac's Syncthing ID in inventory.nix before pairing." >&2
      exit 1
    fi
    /bin/mkdir -p "$HOME/Documents/${personalFolder.label}"

    # Keep the generated identity, API key and local pairings out of the store.
    tmp=$(/usr/bin/mktemp "$state/config.xml.XXXXXX")
    trap '/bin/rm -f "$tmp"' EXIT
    ${pkgs.xmlstarlet}/bin/xmlstarlet ed \
      -s "/configuration[not(folder[@id='${personalFolder.id}'])]" -t elem -n folder \
      -i '/configuration/folder[not(@id)]' -t attr -n id -v '${personalFolder.id}' \
      -i "${folder}[not(@label)]" -t attr -n label -v '${personalFolder.label}' \
      -i "${folder}[not(@path)]" -t attr -n path -v "$HOME/Documents/${personalFolder.label}" \
      -u '/configuration/gui/address' -v '${shared.guiAddress}' \
      -d '/configuration/options/listenAddress' \
      -s '/configuration/options' -t elem -n listenAddress -v '${shared.listenAddress}' \
      ${lib.concatMapStrings peerEdits personalFolder.devices}${optionEdits}"$state/config.xml" > "$tmp"
    /bin/mv "$tmp" "$state/config.xml"
    exec ${syncthing} serve --home="$state" --no-browser --no-upgrade --no-restart
  '';
in {
  environment.systemPackages = [pkgs.syncthing];
  launchd.user.agents.syncthing.serviceConfig = {
    ProgramArguments = ["${start}"];
    RunAtLoad = true;
    KeepAlive = true;
    ThrottleInterval = 10;
  };
}
