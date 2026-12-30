{self, ...}: {
  flake.darwinModules.packages = {pkgs, ...}: {
    imports = [
      ./stremio-darwin.nix
      ./prism-darwin.nix
      ./brave-updates-darwin.nix
      ./gestures-darwin.nix
    ];
    environment.systemPackages = [
      pkgs.fastfetch
      pkgs.stats
      pkgs.tutanota-desktop
      (pkgs.callPackage ./anydrag-darwin.nix {})
      (pkgs.callPackage ./horizon-darwin.nix {})
      (pkgs.callPackage ./moonlight-darwin.nix {})
      (pkgs.callPackage ./switchblade-darwin.nix {})
    ];
    launchd.user.agents = {
      anydrag.serviceConfig = {
        ProgramArguments = ["/usr/bin/open" "-g" "/Applications/Nix Apps/AnyDrag.app"];
        RunAtLoad = true;
      };
      stats.serviceConfig = {
        ProgramArguments = ["/usr/bin/open" "-g" "${pkgs.stats}/Applications/Stats.app"];
        RunAtLoad = true;
      };
      switchblade.serviceConfig = {
        ProgramArguments = ["/usr/bin/open" "-gj" "/Applications/Nix Apps/Switchblade.app"];
        RunAtLoad = true;
      };
    };
  };

  flake.nixosModules.packages = {
    config,
    pkgs,
    ...
  }: let
    selfPkgs = self.packages.${pkgs.stdenv.hostPlatform.system};

    # nh activates the configuration it builds on the machine it runs on. A configuration of another
    # host there replaces this host's services: on a server, it stopped the network. Refuse
    # `--hostname <other>` unless `--target-host` sends it to that host.
    nhGuarded = pkgs.symlinkJoin {
      name = "nh-guarded";
      paths = [pkgs.nh];
      meta.mainProgram = "nh";
      postBuild = ''
        rm $out/bin/nh
        cat > $out/bin/nh <<'EOF'
        #!${pkgs.runtimeShell}
        target_host=
        host_name=
        previous=
        for argument in "$@"; do
          case "$previous" in
            --hostname|-H) host_name=$argument ;;
            --target-host) target_host=$argument ;;
          esac
          case "$argument" in
            --hostname=*) host_name=''${argument#*=} ;;
            --target-host=*) target_host=''${argument#*=} ;;
          esac
          previous=$argument
        done
        this_host=$(${pkgs.hostname}/bin/hostname)
        if [ "$1" = os ] && [ -n "$host_name" ] && [ "$host_name" != "$this_host" ] && [ -z "$target_host" ]; then
          echo "nh: the configuration of $host_name was not activated on $this_host." >&2
          echo "nh: to deploy it to $host_name, add --target-host <user>@$host_name." >&2
          exit 1
        fi
        exec ${pkgs.nh}/bin/nh "$@"
        EOF
        chmod +x $out/bin/nh
      '';
    };

    # The NixOS snowflake drawn in braille dots, in the colours of the official logo. chafa draws
    # it from the SVG at build time; the blank lines it pads around the image are removed.
    fastfetchLogo = pkgs.runCommand "fastfetch-nixos-braille" {nativeBuildInputs = [pkgs.chafa];} ''
      chafa --format symbols --symbols braille --fg-only --colors 256 --size 36x16 \
        ${pkgs.nixos-icons}/share/icons/hicolor/scalable/apps/nix-snowflake.svg \
        | sed -e 's/\x1b\[?25[lh]//g' \
        | awk '{ text = $0; gsub(/\x1b\[[0-9;]*m/, "", text) } text ~ /[^ ]/' > $out
    '';
  in {
    imports = [
      self.nixosModules.bat
      self.nixosModules.cloudflareCli
      self.nixosModules.gh
      self.nixosModules.git
      self.nixosModules.golang
      self.nixosModules.hunk
      self.nixosModules.nodejs
      self.nixosModules.tmux
    ];

    config = {
      programs = {
        htop.enable = true;
        nh = {
          enable = true;
          package = nhGuarded;
          flake = config.nixConfigPath;
          clean = {
            enable = true;
            dates = "weekly";
            extraArgs = "--keep-since 14d --keep 5";
          };
        };
      };

      # fastfetch reads $XDG_CONFIG_DIRS/fastfetch/config.jsonc when the user has no config.
      environment.etc."xdg/fastfetch/config.jsonc".text = builtins.toJSON {
        logo = {
          type = "file-raw";
          source = fastfetchLogo;
          # A raw file holds escape codes, so fastfetch cannot measure it: give the size of chafa's
          # canvas (36 columns), and the 14 lines left after the blank ones are removed.
          width = 36;
          height = 14;
          padding.right = 2;
        };
        # A config file without "modules" shows none: this is fastfetch's default list
        # (fastfetch --gen-config).
        modules = [
          "title"
          "separator"
          "os"
          "host"
          "kernel"
          "uptime"
          "packages"
          "shell"
          "display"
          "de"
          "wm"
          "wmtheme"
          "theme"
          "icons"
          "font"
          "cursor"
          "terminal"
          "terminalfont"
          "cpu"
          "gpu"
          "memory"
          "swap"
          "disk"
          "localip"
          "battery"
          "poweradapter"
          "locale"
          "break"
          "colors"
        ];
      };

      environment.systemPackages = with pkgs; [
        # Security
        age
        sops

        # Core utilities
        bc
        coreutils
        file
        findutils
        gnutar
        gzip
        gnugrep
        gnused
        less
        moreutils
        rename
        tree
        unzip
        which
        xz
        zstd
        zip

        # Shell and editor helpers
        broot
        btop
        chafa
        eza
        fastfetch
        fd
        hexyl
        jq
        lf
        pcre2
        procs
        ripgrep
        ufetch
        zellij

        # Networking and remote access
        curl
        selfPkgs.deploy-rs
        dnsutils
        inetutils
        iproute2
        iputils
        mtr
        netcat-openbsd
        openssh
        rsync
        traceroute
        wget
        whois

        # System administration and inspection
        cronie
        glibc
        lsb-release
        lsof
        pciutils
        plocate
        procps
        psmisc
        pv
        usbutils

        # Documentation and diagnostics
        man-db
        man-pages
        nmap

        # Language tooling
        python3
        uv
      ];
    };
  };
}
