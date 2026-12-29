{inputs, ...}: {
  flake.nixosModules.skills = {
    config,
    lib,
    options,
    ...
  }: let
    cfg = config.ai.skills;
    hasHjemUsers = lib.hasAttrByPath ["hjem" "users"] options;
    hasUserName = lib.hasAttrByPath ["userName"] options;
    skillRoots = [
      ".agents/skills"
      ".claude/skills"
    ];
    skillSources = import ./skill-sources.nix {inherit inputs lib;};
    skillFiles = lib.listToAttrs (
      lib.concatMap (
        root:
          lib.mapAttrsToList (name: source: {
            name = "${root}/${name}";
            value.source = source;
          })
          skillSources
      )
      skillRoots
    );
  in {
    key = "nixconfig:skills";
    options.ai.skills.enable = lib.mkEnableOption "shared AI skill definitions";

    config = lib.optionalAttrs (hasHjemUsers && hasUserName) {
      hjem.users.${config.userName}.files = lib.mkIf cfg.enable skillFiles;
    };
  };
}
