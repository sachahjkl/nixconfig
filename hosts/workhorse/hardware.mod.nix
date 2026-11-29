_: {
  flake.nixosModules.workhorse-hardware = {
    config,
    lib,
    modulesPath,
    ...
  }: let
    inventory = import ../../inventory.nix;
  in {
    imports = [
      (modulesPath + "/installer/scan/not-detected.nix")
    ];

    boot = {
      initrd = {
        availableKernelModules = ["nvme" "xhci_pci" "ahci" "sd_mod"];
        kernelModules = [];
      };
      kernelModules = ["kvm-intel"];
      extraModulePackages = [];
    };

    systemd.network = {
      wait-online.enable = true;
      networks."10-wan" = {
        # Match the OVH public interface by MAC, never Docker bridges, veths, or ts0.
        matchConfig.MACAddress = "d8:5e:d3:61:b7:88";
        address = [
          "${inventory.workhorse.ipv6}/64"
        ];
        routes = [
          {
            Gateway = "2001:41d0:306:aff:ff:ff:ff:ff";
            GatewayOnLink = true;
          }
        ];
        networkConfig = {
          DHCP = "ipv4";
          IPv6AcceptRA = false;
        };
        linkConfig.RequiredForOnline = "routable";
      };
    };

    nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
    hardware.cpu.intel.updateMicrocode = lib.mkDefault config.hardware.enableRedistributableFirmware;
  };
}
