{inputs, ...}: {
  perSystem = {pkgs, ...}: let
    # The latest stable release, ahead of llm-agents (which ships 2.4.6 on 2026-12-09). Remove this override when
    # llm-agents ships 2.5.0 or later.
    version = "2.5.0";
    upstream = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.opencode2;
  in {
    packages.opencode2 = upstream.overrideAttrs (_old: {
      inherit version;
      src = pkgs.fetchurl {
        url = "https://registry.npmjs.org/@opencode/cli-linux-x64/-/cli-linux-x64-${version}.tgz";
        hash = "sha256-p0qzUSX7NmypqjZ8itCIDQSkMO8vM7KxQa0V7Oyx1SI=";
      };
    });
  };
}
