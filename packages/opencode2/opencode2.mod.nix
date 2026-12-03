{inputs, ...}: {
  perSystem = {pkgs, ...}: let
    # The latest stable release, ahead of llm-agents (which ships 2.4.3 on 2026-12-03). Remove this override when
    # llm-agents ships 2.4.4 or later.
    version = "2.4.4";
    upstream = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.opencode2;
  in {
    packages.opencode2 = upstream.overrideAttrs (_old: {
      inherit version;
      src = pkgs.fetchurl {
        url = "https://registry.npmjs.org/@opencode/cli-linux-x64/-/cli-linux-x64-${version}.tgz";
        hash = "sha256-GZ9/7fXYZ4TSFDodIxWjjdHx+YQxrKwsr5bgE5H+0lE=";
      };
    });
  };
}
