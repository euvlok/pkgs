{
  callPackage,
  claude-code,
  lib,
  forUpdate ? false,
}:
let
  manifest = lib.importJSON ./source.json;
  upstreamVersion = manifest.version;
  baseClaudeCode =
    if forUpdate || lib.versionOlder claude-code.version upstreamVersion then
      claude-code.override { inherit manifest; }
    else
      claude-code;
in
baseClaudeCode.overrideAttrs (prevAttrs: {
  passthru = (prevAttrs.passthru or { }) // {
    updateScript = lib.getExe (callPackage ./update.nix { });
    inherit upstreamVersion;
  };
})
