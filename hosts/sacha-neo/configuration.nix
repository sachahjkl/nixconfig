{pkgs, ...}: {
  nixpkgs.hostPlatform = "aarch64-darwin";
  system = {
    stateVersion = 7;
    primaryUser = "sacha";
    defaults = {
      NSGlobalDomain = {
        NSAutomaticWindowAnimationsEnabled = false;
        NSWindowResizeTime = 0.001;
      };
      dock.mineffect = "scale";
    };
  };
  users.users.sacha.home = "/Users/sacha";
  security.pam.services.sudo_local.touchIdAuth = true;

  networking = {
    hostName = "sacha-neo";
    localHostName = "sacha-neo";
    computerName = "sacha-neo";
    knownNetworkServices = ["Wi-Fi"];
    dns = ["1.1.1.1" "1.0.0.1"];
  };

  environment = {
    # Accept only the empty, comments-only file from the Determinate installer.
    etc."nix/nix.custom.conf".knownSha256Hashes = [
      "3bd68ef979a42070a44f8d82c205cfd8e8cca425d91253ec2c10a88179bb34aa"
    ];
    systemPackages = with pkgs; [
      age
      brave-origin
      ghostty-bin
      git
      sops
    ];
  };
  programs.zsh.enable = true;

  services.openssh = {
    enable = true;
    allowUsers = ["sacha"];
    # macOS uses launchd socket activation. Restrict logins in sshd itself.
    extraConfig = ''
      AllowUsers sacha@100.64.0.0/10 sacha@fd7a:115c:a1e0::/48
      AuthenticationMethods publickey
      AuthorizedKeysFile none
      PasswordAuthentication no
      KbdInteractiveAuthentication no
      PermitRootLogin no
    '';
  };
}
