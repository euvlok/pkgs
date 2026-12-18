{
  callPackage,
  fetchzip,
  forUpdate ? false,
  lib,
  soundsource,
}:
let
  upstreamVersion = "6.3.1";
  upstreamSrc = fetchzip {
    url = "https://web.archive.org/web/20261215220031id_/https://cdn.rogueamoeba.com/soundsource/download/SoundSource.zip";
    hash = "sha256-kgwKfp4BqHRznOoSxhf8v1oodn8Npmnc95V5fCD4wvY=";
  };
in
soundsource.overrideAttrs (
  prevAttrs:
  lib.optionalAttrs (forUpdate || lib.versionOlder prevAttrs.version upstreamVersion) {
    version = upstreamVersion;
    src = upstreamSrc;
  }
  // {
    passthru = (prevAttrs.passthru or { }) // {
      inherit upstreamVersion upstreamSrc;
      updateScript = lib.getExe (callPackage ./update.nix { });
    };
  }
)
