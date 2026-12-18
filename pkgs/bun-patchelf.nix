{
  buildPackages,
  lib,
}:
let
  inherit (buildPackages) patchelf stdenvNoCC fetchurl;
  inherit (stdenvNoCC.hostPlatform) system;
  hashes = {
    aarch64-linux = "2281dd071995b449b9ce7c53c71d6d56ec3a280ae1cc66b779442abf624f7c10";
    x86_64-linux = "38861b171079e440b25ac86483284f690d0ee7921dba98b0c8fe04a9b0a11667";
  };
in
# Earlier patchelf versions corrupt Bun's DT_VERDEF (NixOS/patchelf#664)
if lib.versionAtLeast patchelf.version "0.19.3" || !(hashes ? ${system}) then
  patchelf
else
  stdenvNoCC.mkDerivation (finalAttrs: {
    pname = "patchelf";
    version = "0.19.3";
    src = fetchurl {
      url = "https://github.com/NixOS/patchelf/releases/download/${finalAttrs.version}/patchelf-${finalAttrs.version}-${stdenvNoCC.hostPlatform.parsed.cpu.name}.tar.gz";
      sha256 = hashes.${system};
    };
    dontUnpack = true;
    dontBuild = true;
    dontFixup = true;
    installPhase = ''
      mkdir -p "$out"
      tar -xzf "$src" -C "$out" ./bin/patchelf
    '';
    meta.mainProgram = "patchelf";
  })
