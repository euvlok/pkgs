{
  antigravity-hub,
  callPackage,
  fetchurl,
  lib,
  stdenvNoCC,
  forUpdate ? false,
}:
let
  source = lib.importJSON ./source.json;
  usePin = forUpdate || lib.versionOlder antigravity-hub.version source.version;
in
antigravity-hub.overrideAttrs (
  prevAttrs:
  lib.optionalAttrs usePin {
    inherit (source) version;
    src = fetchurl source.platforms.${stdenvNoCC.hostPlatform.system};
  }
  // {
    passthru =
      prevAttrs.passthru
      // lib.optionalAttrs usePin { inherit (source) buildId; }
      // {
        upstreamVersion = source.version;
        updateScript = lib.getExe (callPackage ./update.nix { });
      };
  }
)
