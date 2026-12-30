{pkgs}: {
  name,
  version,
  url,
  hash,
  commands,
}:
pkgs.stdenvNoCC.mkDerivation {
  pname = pkgs.lib.toLower name;
  inherit version;
  src = pkgs.fetchurl {inherit url hash;};
  # These APFS images contain signed bundles. Keep their contents intact.
  nativeBuildInputs = [pkgs._7zz];
  dontUnpack = true;
  dontFixup = true;
  installPhase = ''
    mkdir -p "$out/Applications" "$out/bin"
    7zz x "$src" -o"$out/Applications" "${name}.app"
    ${pkgs.lib.concatStringsSep "\n" (pkgs.lib.mapAttrsToList (command: path: ''
        executable="$out/Applications/${name}.app/Contents/${path}"
        test -x "$executable"
        ln -s "$executable" "$out/bin/${command}"
      '')
      commands)}
  '';
  meta.platforms = ["aarch64-darwin"];
}
