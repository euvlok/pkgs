{
  callPackage,
  codex,
  fetchurl,
  installShellFiles,
  lib,
  patchelf,
  stdenv,
  versionCheckHook,
  writableTmpDirAsHomeHook,
  zstd,
  installShellCompletions ? stdenv.buildPlatform.canExecute stdenv.hostPlatform,
}:
let
  source = lib.importJSON ./source.json;
  platform = source.platforms.${stdenv.hostPlatform.system};
  repo = "openai/codex";
  release = "https://github.com/${repo}/releases";
in
stdenv.mkDerivation {
  pname = "codex";
  inherit (source) version;
  src = fetchurl {
    url = "${release}/download/rust-v${source.version}/${platform.asset}";
    inherit (platform) sha256;
  };

  strictDeps = true;
  dontUnpack = true;
  dontBuild = true;
  dontFixup = true;
  nativeBuildInputs = [
    zstd
  ]
  ++ lib.optionals installShellCompletions [
    installShellFiles
    writableTmpDirAsHomeHook
  ];

  installPhase = ''
    runHook preInstall
    mkdir -p "$out"
    tar --zstd -xf "$src" -C "$out"
    # The static CLI works on musl, but the voice host requires glibc
    ${lib.optionalString stdenv.hostPlatform.isMusl ''
      rm -r "$out/codex-resources/voice"
    ''}
    ${lib.optionalString (stdenv.hostPlatform.isLinux && stdenv.hostPlatform.isGnu) ''
      ${lib.getExe patchelf} --set-interpreter '${stdenv.cc.bintools.dynamicLinker}' \
        "$out/codex-resources/voice/bin/codex-voice-host"
    ''}
    runHook postInstall
  '';
  postInstall = lib.optionalString installShellCompletions ''
    installShellCompletion --cmd codex \
      --bash <("$out/bin/codex" completion bash) \
      --fish <("$out/bin/codex" completion fish) \
      --zsh <("$out/bin/codex" completion zsh)
  '';

  doInstallCheck = true;
  nativeInstallCheckInputs = [ versionCheckHook ];
  passthru = {
    upstreamVersion = source.version;
    updateScript = lib.getExe (
      callPackage ../../../github-release-update.nix {
        inherit repo;
        pname = "codex";
        tagPrefix = "rust-v";
      }
    );
  };
  meta = {
    inherit (codex.meta)
      description
      homepage
      license
      mainProgram
      maintainers
      ;
    changelog = "${release}/tag/rust-v${source.version}";
    platforms = lib.attrNames source.platforms;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
