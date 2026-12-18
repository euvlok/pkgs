{
  lib,
  runCommand,
  makeWrapper,
  bashNonInteractive,
  cacert,
  coreutils,
  ffmpeg-headless,
  jq,
  shellcheck,
  yt-dlp,
}:
let
  runtimeInputs = [
    coreutils
    ffmpeg-headless
    jq
    yt-dlp
  ];
  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.unions [
      ./yt-dlp-script.sh
      ./cli
      ./media
    ];
  };
  script = "${src}/yt-dlp-script.sh";
in
runCommand "yt-dlp-script-${yt-dlp.version}"
  {
    inherit (yt-dlp) version;
    buildInputs = runtimeInputs;
    nativeBuildInputs = [
      makeWrapper
      shellcheck
    ];
    passthru = {
      upstreamVersion = yt-dlp.version;
      updateScript = {
        attrPath = "yt-dlp";
        command = yt-dlp.updateScript;
      };
    };
    meta = {
      description = "yt-dlp download helper script";
      homepage = "https://github.com/euvlok/eupkgs";
      license = lib.licenses.mit;
      mainProgram = "yt-dlp-script";
      platforms = lib.platforms.unix;
    };
  }
  ''
    shellcheck -ax ${script} ${./yt-dlp-script-tests.sh}
    ${lib.getExe bashNonInteractive} ${./yt-dlp-script-tests.sh} ${script}

    mkdir -p "$out/bin"
    makeWrapper ${lib.getExe bashNonInteractive} "$out/bin/yt-dlp-script" \
      --add-flag "${script}" \
      --set YT_DLP_SCRIPT_NAME "yt-dlp-script" \
      --prefix PATH : "${lib.makeBinPath runtimeInputs}" \
      --set-default SSL_CERT_FILE "${cacert}/etc/ssl/certs/ca-bundle.crt"
  ''
