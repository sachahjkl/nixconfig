{
  self,
  lib,
  ...
}:
lib.systems.nixosSystem "house-laptop" {
  module = {config, ...}: {
    imports = [
      self.diskoConfigurations.house-laptop
      self.nixosModules.workstation
      self.nixosModules.hyprland
      self.nixosModules.paravent
      self.nixosModules.house-laptop-hardware
    ];

    terminal.default = "ardoise";
    terminal.ghostty.enable = true;

    services = {
      keepassSync.enable = true;
      paravent.enable = true;
      paravent-greeter = {
        enable = true;
        users = [config.userName];
        mainScreen = "eDP-1";
        keyboard.numLock = false;
      };
    };

    display = {
      monitors = [
        {
          output = "eDP-1";
          scale = 1.25;
        }
      ];
      defaultSession = "shojiwm-uwsm";
    };
    hyprland = {
      cliche.enable = true;
      numLock.defaultState = false;
      laptopMode.enable = true;
    };

    boot.kernelParams = [
      "nvme_core.default_ps_max_latency_us=0"
    ];

    hardware.enableAllFirmware = true;

    system.autoUpgrade = {
      enable = true;
      flake = "${config.nixConfigPath}#house-laptop";
      dates = "daily";
      randomizedDelaySec = "45min";
    };
  };
}
