{inputs, ...}: {
  flake.darwinModules.rex = import ./rex-darwin.nix {inherit (inputs) rex;};

  # Rex, the terminal and session server from Superlogical. Every host that imports this
  # module gets the rex client, its terminfo entry and its ssh guard. A host that sets
  # rex.server.enable also runs the shared server on /run/rex/server.sock.
  flake.nixosModules.rex = {
    config,
    lib,
    options,
    ...
  }: let
    cfg = config.rex;
    rexCfg = config.services.rex;
    # baseUser declares userName; flake check evaluates this module without it.
    userName = lib.attrByPath ["userName"] "sacha" config;
    hasPreservationDirs = lib.hasAttrByPath ["persist" "system" "directories"] options;
  in {
    imports = [inputs.rex.nixosModules.default];

    options.rex.server.enable = lib.mkEnableOption "the shared Rex server, run as the primary user";

    config = lib.mkMerge [
      # The upstream module installs the client only when a server mode is on.
      (lib.mkIf (!cfg.server.enable) {
        environment.systemPackages = [rexCfg.package];
        programs.ssh.extraConfig = lib.mkAfter ''
          Include ${rexCfg.package}/share/rex/ssh_config.d/50-rex.conf
        '';
      })

      (lib.mkIf cfg.server.enable {
        services.rex = {
          enable = true;
          socketActivation = true;
          tailscaleServe.enable = config.services.tailscale.enable;
          tailnetAllowIdentified = config.services.tailscale.enable;
          # The server runs each terminal as its own account. As the rex system account, a
          # terminal has no home, no dotfiles and no sudo. As the owner, it is the owner's shell.
          user = userName;
        };

        users.users.${userName} = {
          extraGroups = [rexCfg.group];
          # The terminals get the account's runtime folder (below), so it must exist from boot
          # and outlive logouts, as the server does.
          linger = true;
        };

        assertions = [
          {
            assertion = config.users.users.${userName}.uid != null;
            message = "rex.server needs a fixed uid for ${userName}: its terminals get /run/user/<uid>.";
          }
        ];

        systemd.services.rex = let
          runtimeUnit = "user-runtime-dir@${toString config.users.users.${userName}.uid}.service";
        in {
          # The upstream unit sets XDG_RUNTIME_DIR to /run/rex, and every terminal inherits it:
          # `systemctl --user`, the user bus and the moshi-hook socket are then not found. Give
          # the terminals the account's own runtime folder. The server finds /run/rex through
          # REX_RUNTIME_DIR, as the login server does.
          environment.XDG_RUNTIME_DIR = lib.mkForce "/run/user/${toString config.users.users.${userName}.uid}";
          requires = [runtimeUnit];
          after = [runtimeUnit];
          # A restart ends the open terminals: a switch must not cut them. A change applies at the
          # next restart of the server or the next boot.
          restartIfChanged = false;
        };

        # A client looks for the account's personal server under $XDG_RUNTIME_DIR/rex and
        # starts one there if none runs. This server runs as the owner, so make it the
        # owner's personal server: every session, local or over ssh://, then reaches it, and it
        # outlives logouts without linger. The unit sets the same directory for itself.
        environment.sessionVariables.REX_RUNTIME_DIR = "/run/rex";

        # The server runs as userName and writes hosts/everywhere.json under /var/lib/rex/overlay.
        systemd.tmpfiles.rules = [
          "d /var/lib/rex 0750 ${userName} ${rexCfg.group} -"
        ];
      })

      # Sessions survive a reboot only if their state does.
      (lib.optionalAttrs hasPreservationDirs {
        persist.system.directories = lib.mkIf cfg.server.enable [
          {
            directory = "/var/lib/rex";
            user = userName;
            inherit (rexCfg) group;
            mode = "0750";
          }
        ];
      })
    ];
  };
}
