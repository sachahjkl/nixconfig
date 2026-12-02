{inputs, ...}: {
  perSystem = {pkgs, ...}: let
    # The release line does not carry the Google AI Ultra sign-in yet: it merged into `dev` on
    # 2026-12-01 behind the `google_ai_plan` flag, which releases ship off. Pin the dev executable
    # until a release includes it. Remove this override when llm-agents ships a version that has it.
    devVersion = "0.0.0-dev-1384";
    upstream = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.opencode2;
  in {
    packages.opencode2 = upstream.overrideAttrs (_old: {
      version = devVersion;
      src = pkgs.fetchurl {
        url = "https://registry.npmjs.org/@opencode/cli-linux-x64/-/cli-linux-x64-${devVersion}.tgz";
        hash = "sha256-kLCmA57NhqYZzUxKf9fmZaqwwL7sc7Zhe7ku1PCTd/8=";
      };
      # The dev executable reports 0.0.0-dev-<n>, which upstream's version checks reject.
      doInstallCheck = false;
    });
  };
}
