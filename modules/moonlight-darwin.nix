{
  stdenvNoCC,
  fetchurl,
  _7zz,
}:
stdenvNoCC.mkDerivation rec {
  pname = "moonlight-qt";
  version = "6.2.0";
  src = fetchurl {
    url = "https://github.com/moonlight-stream/moonlight-qt/releases/download/v${version}/Moonlight-${version}.dmg";
    hash = "sha256-Q2F+UhDVOWj8+0pGUm0WJakFbG/pfnMWc8MRk9rndvw=";
  };
  nativeBuildInputs = [_7zz];
  # Moonlight ships an APFS image, which undmg cannot read.
  unpackPhase = ''
    7zz x "$src" 'Moonlight.app/*' -snld
  '';
  sourceRoot = "Moonlight.app";
  dontFixup = true;
  installPhase = ''
    mkdir -p "$out/Applications"
    cp -R . "$out/Applications/Moonlight.app"
  '';
  meta.platforms = ["aarch64-darwin"];
}
