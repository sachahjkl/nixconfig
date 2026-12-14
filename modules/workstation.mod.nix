{self, ...}: {
  flake.nixosModules.workstation = {
    config,
    lib,
    pkgs,
    ...
  }: let
    inventory = import ../inventory.nix;
  in {
    imports = [
      self.nixosModules.common
      self.nixosModules.appearance
      self.nixosModules.baseSystem
      self.nixosModules.desktop
      self.nixosModules.desktop-packages
      self.nixosModules.disko
      self.nixosModules.foot
      self.nixosModules.ghostty
      self.nixosModules.home-manager
      self.nixosModules.keepassSync
      ./keepass-workstation.nix
      self.nixosModules.kernelHardening
      self.nixosModules.kitty
      self.nixosModules.meshcentral
      self.nixosModules.steam
      self.nixosModules.tailscale
      self.nixosModules.terminal
      self.nixosModules.vscode
      self.nixosModules.windowsApps
      self.nixosModules.yubikeySshKeys
    ];

    ai = {
      enable = true;
      herdr.enable = true;
    };

    sharedSops.ageKeyFile = lib.mkDefault "/persist/var/lib/sops-nix/key.txt";
    sharedSops.passwordHashSecretName = lib.mkDefault "shared/password-hash";
    network.tailscale.sopsSecretName = lib.mkDefault "tailscale/user-authkey";

    # The OpenCode server starts with the session.
    opencode.session.enable = true;

    nix = {
      buildMachines = [
        {
          hostName = "workhorse.sacha.house";
          maxJobs = 16;
          protocol = "ssh-ng";
          speedFactor = 4;
          sshKey = "${config.homeDirectory}/.ssh/far-from-home";
          sshUser = "sacha";
          system = "x86_64-linux";
          supportedFeatures = ["benchmark" "big-parallel" "kvm" "nixos-test"];
        }
        {
          hostName = "homelab";
          maxJobs = 8;
          protocol = "ssh-ng";
          speedFactor = 2;
          sshKey = "${config.homeDirectory}/.ssh/far-from-home";
          sshUser = "sacha";
          system = "x86_64-linux";
          supportedFeatures = ["benchmark" "big-parallel" "kvm" "nixos-test"];
        }
      ];
      distributedBuilds = lib.mkDefault true;
      # Local builds are background work: the desktop, its compositor and its programs get the
      # CPU and the disk first.
      daemonCPUSchedPolicy = "batch";
      daemonIOSchedClass = "idle";
    };

    # The Nix daemon connects to the build machines as root, and /root is not persistent.
    # Declare their SSH host keys so that root can verify them.
    programs.ssh.knownHosts.workhorse = {
      hostNames = ["workhorse" "workhorse.sacha.house" "workhorse.panthera-python.ts.net" inventory.workhorse.ipv4];
      publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGw7MZtyg2YWvJeNKYIE+5AdT+wRd83dSaIpIMePxc9g";
    };

    programs.ssh.knownHosts.homelab = {
      hostNames = ["homelab" "homelab.panthera-python.ts.net" inventory.homelab.tailnet];
      publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIM+2UxmrXUSQ6n+7g9TxNeE1+jMyaeSl/ykFJvvSYRPl";
    };

    # secret-tool, the keyring backend of the secrets plugin of OpenCode.
    environment.systemPackages = [pkgs.libsecret];

    editor = {
      vscode.enable = true;
      graphical = "gnome-text-editor";
    };
  };
}
