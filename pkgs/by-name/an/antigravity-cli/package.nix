{
  antigravity-cli,
  callPackage,
  fetchurl,
  lib,
  stdenvNoCC,
  forUpdate ? false,
}:
let
  sources = lib.importJSON ./source.json;
  usePin = forUpdate || lib.versionOlder antigravity-cli.version sources.version;
  inherit (stdenvNoCC.hostPlatform) system libc;
  asset =
    sources.platforms.${system}.${libc} or (throw "Unsupported platform: ${system} with ${libc}");
in
antigravity-cli.overrideAttrs (
  prevAttrs:
  lib.optionalAttrs usePin {
    inherit (sources) version;
    src = fetchurl asset;
    meta = prevAttrs.meta // {
      platforms = lib.attrNames sources.platforms;
    };
  }
  // {
    passthru =
      (prevAttrs.passthru or { })
      // lib.optionalAttrs usePin {
        inherit sources;
        wholeVersion = builtins.baseNameOf (builtins.dirOf (builtins.dirOf asset.url));
      }
      // {
        upstreamVersion = sources.version;
        updateScript = lib.getExe (callPackage ./update.nix { });
      };
  }
)
