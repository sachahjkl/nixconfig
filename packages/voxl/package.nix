# voxl, browser remote desktop for an X11 display (github:tembo/voxl), built
# with the project's own derivation at a pinned main-branch commit.
{pkgs}: let
  src = pkgs.fetchFromGitHub {
    owner = "tembo";
    repo = "voxl";
    # The main branch after 0.3.4: HTTPS (--tls), which a browser needs
    # for WebCodecs anywhere but localhost, is in no release yet.
    rev = "aaa3e6d0dd1278df84344fec243ee58e3c841ead";
    hash = "sha256-GuwmjbBnfbBANIM49dIWfw81dWsrZdxmBAQl8+6eOrE=";
  };
in {
  # The derivation type-checks the web client with tsc before the build; the
  # project pins TypeScript 5.8 and nixpkgs' newer one rejects a lib type
  # (ArrayBufferLike). The bundle is esbuild's (build.rs), which does not
  # depend on that check.
  voxl = (pkgs.callPackage "${src}/default.nix" {}).overrideAttrs {preBuild = "";};
  # Xvfb with the project's patch for smooth scrolling (its README).
  xvfb = pkgs.callPackage "${src}/xvfb.nix" {};
}
