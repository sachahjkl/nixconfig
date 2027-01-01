_: {
  flake.nixosModules.preservation = {
    config,
    lib,
    pkgs,
    ...
  }: let
    user = config.userName;
    persistentRoot = toString config.persist.persistentStoragePath;
    tmpDisk = "${persistentRoot}/tmp-disk";
    tmpRetired = "${persistentRoot}/tmp-retired";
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
        lib.mkEnableOption "bind-mounting /persist/tmp-disk onto /tmp"
        // {
          default = true;
        };

      tmpDisk.deferCleanup = lib.mkEnableOption "deferring cleanup of the previous boot's temporary files";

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
        # Builds need more space than the root tmpfs provides.
        fileSystems."/tmp" = {
          device = tmpDisk;
          fsType = "none";
          options = ["bind" "x-systemd.requires-mounts-for=${persistentRoot}"];
        };
        boot.tmp.cleanOnBoot = !config.persist.tmpDisk.deferCleanup;
      })

      (lib.mkIf (config.persist.tmpDisk.enable && config.persist.tmpDisk.deferCleanup) {
        systemd.services.prepare-tmp-disk = {
          description = "Prepare the temporary directory on the persistent disk";
          requiredBy = ["tmp.mount"];
          before = ["tmp.mount"];
          restartIfChanged = false;
          unitConfig = {
            DefaultDependencies = false;
            RequiresMountsFor = [persistentRoot];
            ConditionPathIsMountPoint = "!/tmp";
          };
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
          };
          path = [pkgs.coreutils];
          script = ''
            source=${lib.escapeShellArg tmpDisk}
            retired=${lib.escapeShellArg tmpRetired}
            test ! -L "$retired"
            install -d -o root -g root -m 0700 -- "$retired"
            if [[ -e "$source" || -L "$source" ]]; then
              mv -T --no-copy -- "$source" "$retired/''${INVOCATION_ID:?}"
            fi
            install -d -o root -g root -m 1777 -- "$source"
          '';
        };
        systemd.tmpfiles.rules = ["d ${tmpRetired} 0700 root root 0"];
      })
    ]);
  };
}
