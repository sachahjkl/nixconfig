{lib, ...}: let
  shellAliases = {
    ls = "eza";
    vim = "nvim";
  };
  interactive = pkgs: ''
    set fish_greeting
    fish_vi_key_bindings

    set --global --export CARAPACE_EXCLUDES nix
    ${lib.getExe pkgs.carapace} _carapace fish | source
  '';
in {
  flake.darwinModules.fish = {
    config,
    pkgs,
    ...
  }: {
    environment.systemPackages = with pkgs; [
      carapace
      eza
      fzf
      neovim
      starship
      zoxide
    ];
    programs.fish = {
      enable = true;
      inherit shellAliases;
      interactiveShellInit =
        ''
          if not contains -- /run/current-system/sw/bin $PATH
            set -gx PATH $PATH /run/current-system/sw/bin
          end
        ''
        + interactive pkgs
        + ''
          ${lib.getExe pkgs.fzf} --fish | source
          ${lib.getExe pkgs.zoxide} init fish --cmd cd | source
          ${lib.getExe pkgs.starship} init fish | source
        '';
    };
    programs.zsh.interactiveShellInit = lib.mkAfter ''
      if [[ -o login && -t 0 && -z ''${ZSH_EXECUTION_STRING-} && $USER == ${lib.escapeShellArg config.system.primaryUser} ]]; then
        exec ${lib.getExe pkgs.fish} --login
      fi
    '';
  };

  flake.nixosModules.fish = {
    config,
    pkgs,
    ...
  }: {
    persist.user.directories = [".local/share/fish"];

    programs = {
      fish = {
        enable = true;
        # Carapace provides completions without rebuilding one derivation per system package.
        generateCompletions = false;
        inherit shellAliases;
      };

      starship.enable = true;
    };

    users.users.${config.userName}.shell = pkgs.fish;

    environment.systemPackages = [pkgs.carapace];

    hjem.users.${config.userName}.rum.programs = {
      fish = {
        enable = true;
        package = null;
        config = interactive pkgs;
        functions.lf = ''
          cd "$(command lf -print-last-dir $argv)"
        '';
      };

      fzf = {
        enable = true;
        integrations.fish.enable = true;
      };

      zoxide = {
        enable = true;
        flags = ["--cmd cd"];
        integrations.fish.enable = true;
      };
    };
  };
}
