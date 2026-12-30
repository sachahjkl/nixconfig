{
  inputs,
  lib,
}: let
  entries = builtins.readDir inputs.skills;
  names = lib.filter (
    name: entries.${name} == "directory" && builtins.pathExists (inputs.skills + "/${name}/SKILL.md")
  ) (builtins.attrNames entries);
in
  lib.genAttrs names (name: inputs.skills + "/${name}")
  // {
    socratic-tutor = inputs.janestreet-agent-skills + "/socratic-tutor";
    live-tweeting = ./skills/live-tweeting;
  }
