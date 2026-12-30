{
  stdenvNoCC,
  fetchurl,
  unzip,
}:
stdenvNoCC.mkDerivation rec {
  pname = "horizon-launcher";
  version = "0.2.167";
  src = fetchurl {
    url = "https://github.com/horizon-rust/horizon/releases/download/launcher%40${version}/horizon-launcher-macos-arm64.zip";
    hash = "sha256-M7+OMDXyukXEtUVHXL72MRcu7LOJqq3hzVSiUeeWfQc=";
  };
  nativeBuildInputs = [unzip];
  sourceRoot = "Horizon.app";
  # Preserve the upstream app bundle and its ad hoc signature.
  dontFixup = true;
  installPhase = ''
    mkdir -p "$out/Applications"
    cp -R . "$out/Applications/Horizon.app"
  '';
  meta.platforms = ["aarch64-darwin"];
}
