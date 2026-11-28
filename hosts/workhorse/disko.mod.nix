_: {
  flake.diskoConfigurations.workhorse = {
    disko.devices = {
      disk = {
        # Disko formats disks in alphabetical order. Keep the unformatted Btrfs
        # member partition on nvme0 and create the multi-device Btrfs RAID0/RAID1
        # array on nvme1 once both partitions exist.
        # Replace /dev/nvme0n1 and /dev/nvme1n1 with exact /dev/disk/by-id/... paths
        # from OVH rescue mode before running nixos-anywhere.
        nvme0 = {
          type = "disk";
          device = "/dev/nvme0n1";
          content = {
            type = "gpt";
            partitions = {
              boot = {
                size = "1M";
                type = "EF02";
              };
              esp = {
                name = "workhorse-esp-0";
                size = "1G";
                type = "EF00";
                content = {
                  type = "filesystem";
                  format = "vfat";
                  mountpoint = "/boot";
                  mountOptions = ["umask=0077"];
                };
              };
              swap = {
                name = "workhorse-swap-0";
                size = "16G";
                content = {
                  type = "swap";
                  discardPolicy = "both";
                };
              };
              btrfs = {
                name = "workhorse-btrfs-0";
                size = "100%";
              };
            };
          };
        };

        nvme1 = {
          type = "disk";
          device = "/dev/nvme1n1";
          content = {
            type = "gpt";
            partitions = {
              boot = {
                size = "1M";
                type = "EF02";
              };
              esp = {
                name = "workhorse-esp-1";
                size = "1G";
                type = "EF00";
              };
              swap = {
                name = "workhorse-swap-1";
                size = "16G";
                content = {
                  type = "swap";
                  discardPolicy = "both";
                };
              };
              btrfs = {
                name = "workhorse-btrfs-1";
                size = "100%";
                content = {
                  type = "btrfs";
                  extraArgs = [
                    "-f"
                    "-L"
                    "workhorse"
                    "-d"
                    "raid0"
                    "-m"
                    "raid1"
                    "/dev/disk/by-partlabel/workhorse-btrfs-0"
                  ];
                  subvolumes = {
                    "/persist" = {
                      mountpoint = "/persist";
                      mountOptions = ["subvol=persist" "compress=zstd" "noatime" "space_cache=v2"];
                    };

                    "/nix" = {
                      mountpoint = "/nix";
                      mountOptions = ["subvol=nix" "compress=zstd" "noatime" "space_cache=v2"];
                    };
                  };
                };
              };
            };
          };
        };
      };

      nodev."/" = {
        fsType = "tmpfs";
        mountOptions = ["size=25%" "mode=755"];
      };
    };
  };
}
