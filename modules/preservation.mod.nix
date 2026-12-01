_: {
  flake.nixosModules.preservation = {
    config,
    lib,
    ...
  }: let
    user = config.userName;
  in {
    options.persist = {
      enable =
        lib.mkEnableOption "ephemeral root state preservation"
        // {
          default = true;
        };

      persistentStoragePath = lib.mkOption {
        type = lib.types.path;
        default = /persist;
        description = "Persistent storage root used by preservation.";
      };

      tmpDisk.enable =
        lib.mkEnableOption "bind-mounting /persist/tmp-disk onto /tmp/disk"
        // {
          default = true;
        };

      system = {
        directories = lib.mkOption {
          type = lib.types.listOf (lib.types.oneOf [lib.types.str lib.types.attrs]);
          default = [];
          description = "Additional system directories to persist, typically declared by service or app modules.";
        };

        files = lib.mkOption {
          type = lib.types.listOf (lib.types.oneOf [lib.types.str lib.types.attrs]);
          default = [];
          description = "Additional system files to persist, typically declared by service or app modules.";
        };
      };

      user = {
        directories = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [];
          description = "Additional user directories to persist, typically declared by app modules.";
        };

        files = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [];
          description = "Additional user files to persist, typically declared by app modules.";
        };
      };
    };

    config = lib.mkIf config.persist.enable (lib.mkMerge [
      {
        # SOPS neededForUsers secrets can be decrypted before preservation bind mounts exist,
        # so key files referenced directly under /persist must have the backing filesystem mounted early.
        fileSystems.${toString config.persist.persistentStoragePath}.neededForBoot = lib.mkDefault true;

        preservation = {
          enable = true;
          preserveAt.${toString config.persist.persistentStoragePath} = {
            commonMountOptions = [
              "x-gvfs-hide"
              "x-gdu.hide"
            ];

            directories = lib.unique (
              [
                # Since NixOS 26.11 the activation runs in the initrd. Without
                # this mount there, it does not see the uid and gid maps and
                # gives new ids to the dynamic users and groups.
                {
                  directory = "/var/lib/nixos";
                  inInitrd = true;
                }
                "/var/lib/sops-nix"
                "/var/lib/systemd/coredump"
                "/var/log"
              ]
              ++ config.persist.system.directories
            );

            files =
              [
                {
                  file = "/etc/machine-id";
                  inInitrd = true;
                }
              ]
              ++ config.persist.system.files;

            users.${user} = {
              # $HOME is on the tmpfs and these folders are bind mounts from
              # the persistent filesystem. GLib uses ~/.local/share/Trash only
              # for files on $HOME's own device; for the others it uses a
              # .Trash-<uid> at the top of their mount, which it allows only on
              # mounts marked x-gvfs-trash. trash:/// shows them all.
              commonMountOptions = ["x-gvfs-trash"];
              directories = lib.unique ([
                  ".cache"
                  ".gnupg"
                  ".local/share/applications"
                  ".local/share/keyrings"
                  ".local/state"
                  ".ssh"
                  "Desktop"
                  "Documents"
                  "Downloads"
                  "Music"
                  "Pictures"
                  "Projects"
                  "Public"
                  "Templates"
                  "Videos"
                ]
                ++ config.persist.user.directories);

              files = config.persist.user.files;
            };
          };
        };

        # The service is useless on ephemeral rootfs (already handled by preservation).
        systemd.services.systemd-machine-id-commit.enable = false;
      }

      (lib.mkIf config.persist.tmpDisk.enable {
        # /tmp is on the tmpfs root: a file there uses memory, and the root is
        # small. /tmp/disk is a folder of the persistent disk, for large
        # temporary files (builds, virtual machine disks): TMPDIR=/tmp/disk.
        # systemd-tmpfiles removes what is older than 7 days.
        systemd = {
          tmpfiles.rules = [
            "d ${toString config.persist.persistentStoragePath}/tmp-disk 1777 root root 7d"
          ];
          mounts = [
            {
              description = "Large temporary files, on the persistent disk";
              what = "${toString config.persist.persistentStoragePath}/tmp-disk";
              where = "/tmp/disk";
              type = "none";
              options = "bind";
              # The source folder is made by systemd-tmpfiles, which runs after
              # local-fs.target. A mount under /tmp joins local-fs.target by
              # default, which makes an ordering cycle: systemd then drops the
              # mount. Without the default dependencies it mounts after tmpfiles.
              unitConfig = {
                DefaultDependencies = false;
                RequiresMountsFor = [(toString config.persist.persistentStoragePath)];
              };
              after = ["systemd-tmpfiles-setup.service"];
              requires = ["systemd-tmpfiles-setup.service"];
              before = ["umount.target"];
              conflicts = ["umount.target"];
              wantedBy = ["multi-user.target"];
            }
          ];
        };
      })
    ]);
  };
}
