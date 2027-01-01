{
  stdenvNoCC,
  fetchurl,
  _7zz,
}:
stdenvNoCC.mkDerivation rec {
  pname = "keepassium";
  version = "2.7.178";
  src = fetchurl {
    url = "https://github.com/keepassium/KeePassium/releases/download/${version}/KeePassium-${version}.dmg";
    hash = "sha256-byhjUIsN+bO5UJfecXDbaprFYx6tycRKuuKgcgJMxzA=";
  };
  nativeBuildInputs = [_7zz];
  # 7zz otherwise extracts disk image metadata as files outside the signature.
  unpackPhase = ''
    7zz x "$src" 'Install KeePassium/KeePassium.app/*' -snld -sns-
  '';
  sourceRoot = "Install KeePassium/KeePassium.app";
  # Fixup can change files covered by the upstream signature.
  dontFixup = true;
  installPhase = ''
    mkdir -p "$out/Applications"
    cp -R . "$out/Applications/KeePassium.app"
  '';
  meta.platforms = ["aarch64-darwin"];
}
