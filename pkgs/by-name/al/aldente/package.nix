{
  aldente,
  callPackage,
  fetchurl,
  forUpdate ? false,
  lib,
}:
let
  repo = "AppHouseKitchen/AlDente-Battery_Care_and_Monitoring";
  upstreamVersion = "1.40.3";
  upstreamSrc = fetchurl {
    url = "https://github.com/${repo}/releases/download/${upstreamVersion}/AlDente.dmg";
    hash = "sha256-R+87MEFaBJFzylZOxNNLzt8igGk05hPR+b8HI8iNfNs=";
  };
in
aldente.overrideAttrs (
  prevAttrs:
  lib.optionalAttrs (forUpdate || lib.versionOlder prevAttrs.version upstreamVersion) {
    version = upstreamVersion;
    src = upstreamSrc;
  }
  // {
    passthru = (prevAttrs.passthru or { }) // {
      inherit upstreamVersion upstreamSrc;
      updateScript = lib.getExe (callPackage ./update.nix { inherit repo; });
    };
  }
)
