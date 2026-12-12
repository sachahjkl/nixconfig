_: {
  flake.nixosModules.desktop-packages = {
    config,
    lib,
    pkgs,
    ...
  }: let
    desktopEssentials = with pkgs; [
      baobab
      bitwarden-cli
      (callPackage ../packages/bw-browse {})
      hunspell
      hunspellDicts.en-us
      hunspellDicts.fr-any
      keepassxc
      libreoffice-qt
      losslesscut-bin
      p7zip
      qalculate-gtk
    ];

    # The libvesktop native module and the tray need libstdc++.so.6.
    # The nixpkgs 26.05 wrapper no longer puts it in LD_LIBRARY_PATH (nixpkgs PR #490307).
    equibop = pkgs.equibop.overrideAttrs (old: {
      postFixup =
        old.postFixup
        + ''
          wrapProgram $out/bin/equibop \
            --prefix LD_LIBRARY_PATH : ${pkgs.lib.makeLibraryPath [(pkgs.lib.getLib pkgs.stdenv.cc.cc)]}
        '';
    });
  in {
    # What programs built for other Linux systems open (nix-ld): a window, a GPU device, fonts, sound.
    programs.nix-ld.libraries = with pkgs; [
      alsa-lib
      dbus
      fontconfig
      freetype
      libglvnd
      libopus
      libx11
      libxcb
      libxcb-cursor
      libxkbcommon
      vulkan-loader
      wayland
    ];

    environment.systemPackages =
      desktopEssentials
      ++ [equibop]
      ++ (with pkgs; [
        alsa-utils
        audacity
        efibootmgr
        fff
        ffmpeg-full
        gparted
        imagemagick
        mediainfo
        mpv
        pwvucontrol
        qemu
        sbctl
        seahorse
        spice
        spice-gtk
        telegram-desktop
        virt-viewer
        vlc
        xdg-utils
        zed-editor
        neovide
        gnome-text-editor
      ]);

    environment.shellAliases = {
      bw-perso = ''BITWARDENCLI_APPDATA_DIR="$HOME/.config/Bitwarden CLI/perso" bw'';
      bw-catamania = ''BITWARDENCLI_APPDATA_DIR="$HOME/.config/Bitwarden CLI/catamania" bw'';
    };

    persist.user = {
      directories = [
        ".audacity-data"
        ".config/Bitwarden CLI"
        # The Froment Software programs (Tower, papier, classeur, cliche...): their
        # settings, data and state, which the root's tmpfs lost at each boot.
        ".config/FromentSoftware"
        ".local/share/FromentSoftware"
        ".local/state/FromentSoftware"
        ".config/equibop"
        ".config/vlc"
        ".config/zed"
        ".local/share/TelegramDesktop"
        ".local/share/zed"
      ];

      files = [
        ".config/equibop-flags.conf"
      ];
    };

    # dconf is not persisted, so GNOME Text Editor gets these settings at each
    # boot. .editorconfig and modelines still override the indentation.
    programs.dconf.profiles.user.databases = [
      {
        settings."org/gnome/TextEditor" = with lib.gvariant; {
          use-system-font = false;
          custom-font = "${config.theme.fonts.mono} 12";
          style-variant = "follow";
          show-line-numbers = true;
          highlight-current-line = true;
          highlight-matching-brackets = true;
          indent-style = "space";
          tab-width = mkUint32 4;
          spellcheck = false;
          discover-settings = true;
        };
      }
    ];

    hjem.users.${config.userName}.rum.programs = {
      # Disabled on purpose so Zed keeps a writable user-managed config.
      # zed = {
      #   enable = true;
      #   settings = {
      #     load_direnv = "shell_hook";
      #     vim_mode = false;
      #     ui_font_family = config.theme.fonts.sans;
      #     buffer_font_family = config.theme.fonts.mono;
      #     buffer_font_size = 14;
      #     theme = {
      #       mode = "system";
      #       light = "One Light";
      #       dark = "One Dark";
      #     };
      #   };
      # };

      neovide = {
        enable = true;
        package = null;
        settings = {
          theme = "auto";
          vsync = true;
          maximized = false;
          font = {
            normal = [config.theme.fonts.mono];
            size = 14.0;
          };
        };
      };
    };
  };
}
