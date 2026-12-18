{
  yt-dlp,
  fetchFromGitHub,
  lib,
  nix-update-script,
  forUpdate ? false,
  stdenvNoCC,
  python3Packages,
  deno,
  jsRuntime ? deno,
  atomicparsleySupport ? true,
  ffmpegSupport ? true,
  javascriptSupport ? true,
  rtmpSupport ? true,
  withAlias ? false,
  withSecretStorage ? !stdenvNoCC.hostPlatform.isDarwin,
  ...
}:
let
  sources = lib.importJSON ./source.json;
  inherit (sources) ejs;
  upstreamVersion = sources.version;
  baseYtDlp = yt-dlp.override {
    inherit
      atomicparsleySupport
      ffmpegSupport
      javascriptSupport
      jsRuntime
      rtmpSupport
      withAlias
      withSecretStorage
      ;
    # Keep the JS solver in sync when overriding an older nixpkgs package set
    python3Packages = python3Packages.overrideScope (
      _: prev: {
        yt-dlp-ejs =
          if lib.versionOlder prev.yt-dlp-ejs.version ejs.version then
            prev.yt-dlp-ejs.overridePythonAttrs (
              finalAttrs: prevAttrs: {
                inherit (ejs) version;
                src = prevAttrs.src.override {
                  tag = finalAttrs.version;
                  hash = ejs.srcHash;
                };
                pnpmDeps = prevAttrs.pnpmDeps.override {
                  inherit (finalAttrs) src version;
                  hash = ejs.pnpmDepsHash;
                };
              }
            )
          else
            prev.yt-dlp-ejs;
      }
    );
  };
in
baseYtDlp.overrideAttrs (
  prevAttrs:
  lib.optionalAttrs (forUpdate || lib.versionOlder prevAttrs.version upstreamVersion) {
    version = upstreamVersion;
    src = fetchFromGitHub {
      inherit (prevAttrs.src) owner repo;
      rev = sources.rev;
      hash = sources.srcHash;
    };
  }
  // {
    # nix-update's merged-patch probe only produces `out`, not Python's
    # extra outputs. The pin file owns no patches; check them at build time
    patches = lib.optionals (!forUpdate) (
      (prevAttrs.patches or [ ]) ++ [ ./prefer-matching-gnome-keyring-application.patch ]
    );
    passthru = (prevAttrs.passthru or { }) // {
      updateScript = nix-update-script {
        extraArgs = [
          "--version=branch=master"
          "--override-filename"
          (toString ./source.json)
        ];
      };
      inherit upstreamVersion;
    };
  }
)
