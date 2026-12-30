{
  stdenvNoCC,
  fetchurl,
  _7zz,
}:
stdenvNoCC.mkDerivation rec {
  pname = "anydrag";
  version = "26.12.131";
  src = fetchurl {
    url = "https://github.com/XueshiQiao/AnyDrag/releases/download/v${version}/AnyDrag.dmg";
    hash = "sha256-B5Y8dDnCSYRg0G4k7lXyXKdifoM6ORULYx+c6jBTb6s=";
  };
  nativeBuildInputs = [_7zz];
  unpackPhase = ''
    7zz x "$src" 'AnyDrag/AnyDrag.app/*' -snld
  '';
  sourceRoot = "AnyDrag/AnyDrag.app";
  dontFixup = true;
  installPhase = ''
    mkdir -p "$out/Applications"
    cp -R . "$out/Applications/AnyDrag.app"
  '';
  meta.platforms = ["aarch64-darwin"];
}
