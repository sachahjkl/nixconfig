{
  stdenvNoCC,
  fetchurl,
  unzip,
}:
stdenvNoCC.mkDerivation rec {
  pname = "switchblade";
  version = "0.1.12";
  src = fetchurl {
    name = "Switchblade.zip";
    url = "https://anoma.ly/release/switchblade/files/71d49de49ceb3f6ac2f5b0fd594ba3de6fcfdb82809dbce7a0201e21c5aa1aa3/Switchblade-${version}-macos-arm64.zip";
    hash = "sha256-cdSd5JzrP2rC9bD9WUuj3m/P24KAnbznoCAeIcWqGqM=";
  };
  nativeBuildInputs = [unzip];
  sourceRoot = "Switchblade.app";
  # Preserve the signature on the launcher.
  dontFixup = true;
  installPhase = ''
    mkdir -p "$out/Applications" "$out/bin"
    cp -R . "$out/Applications/Switchblade.app"
    ln -s "$out/Applications/Switchblade.app/Contents/MacOS/switchblade" "$out/bin/switchblade"
  '';
  meta.platforms = ["aarch64-darwin"];
}
