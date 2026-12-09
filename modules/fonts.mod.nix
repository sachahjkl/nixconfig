_: {
  flake.nixosModules.fonts = {
    config,
    pkgs,
    ...
  }: {
    fonts = {
      fontconfig = {
        enable = true;
        antialias = true;
        defaultFonts = {
          sansSerif = [config.theme.fonts.sans];
          serif = [config.theme.fonts.sans];
          monospace = [config.theme.fonts.mono];
          emoji = ["Noto Color Emoji"];
        };
        hinting = {
          enable = true;
          style = "full";
        };
        subpixel.rgba = "rgb";
      };

      packages = with pkgs;
        [
          inter
          noto-fonts
          noto-fonts-color-emoji
          # Ligatures, cursive italics and Nerd Font icons.
          maple-mono.NF
        ]
        # Coding fonts patched with the Nerd Font icons, to try in the terminals and editors.
        ++ (with nerd-fonts; [
          _0xproto
          caskaydia-cove # Cascadia Code
          comic-shanns-mono # a coding font in the style of Comic Sans
          commit-mono
          departure-mono # pixel font
          fantasque-sans-mono
          fira-code
          fira-mono
          geist-mono
          iosevka
          jetbrains-mono
          lilex
          martian-mono
          monaspace # GitHub's family: Argon, Krypton, Neon, Radon, Xenon
          recursive-mono
          victor-mono
          zed-mono
        ]);
    };
  };
}
