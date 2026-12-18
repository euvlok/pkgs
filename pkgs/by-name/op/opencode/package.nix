{
  alsa-lib,
  callPackage,
  curl,
  fetchurl,
  installShellFiles,
  lib,
  libpulseaudio,
  libxcb,
  makeWrapper,
  opencode,
  ripgrep,
  stdenv,
  sysctl,
  unzip,
  versionCheckHook,
  wayland,
  writableTmpDirAsHomeHook,
}:
let
  source = lib.importJSON ./source.json;
  inherit (stdenv.hostPlatform)
    system
    isDarwin
    isLinux
    isMusl
    ;
  platform = (if isMusl then source.musl else source.platforms).${system};
  repo = "anomalyco/opencode";
  release = "https://github.com/${repo}/releases";
  patcher = callPackage ../../../bun-patchelf.nix { };
  runtimeLibs = [
    stdenv.cc.cc.lib
    wayland
    libxcb
    alsa-lib
    libpulseaudio
  ];
in
stdenv.mkDerivation (finalAttrs: {
  pname = "opencode";
  inherit (source) version;
  src = fetchurl {
    url = "${release}/download/v${source.version}/${platform.asset}";
    inherit (platform) sha256;
  };

  strictDeps = true;
  dontUnpack = true;
  dontBuild = true;
  # Preserve the signed Mach-O and Bun's embedded payload
  dontFixup = true;
  nativeBuildInputs = [
    installShellFiles
    makeWrapper
    writableTmpDirAsHomeHook
  ]
  ++ lib.optional isDarwin unzip;
  env.OPENCODE_DISABLE_MODELS_FETCH = "true";
  installPhase = ''
    runHook preInstall
    mkdir -p "$out/bin" "$out/share"
    ${if isDarwin then ''unzip -q "$src" -d "$out/bin"'' else ''tar -xzf "$src" -C "$out/bin"''}
    chmod 755 "$out/bin/opencode"
    ${lib.optionalString isLinux ''
      ${lib.getExe patcher} --set-interpreter '${stdenv.cc.bintools.dynamicLinker}' \
        --force-rpath --set-rpath '${lib.makeLibraryPath runtimeLibs}' "$out/bin/opencode"
    ''}
    wrapProgram "$out/bin/opencode" \
      --set OPENCODE_DISABLE_AUTOUPDATE true \
      --suffix PATH : ${lib.makeBinPath ([ ripgrep ] ++ lib.optional isDarwin sysctl)}
    cp ${./schemas}/*.json "$out/share/"
    runHook postInstall
  '';
  postInstall = lib.optionalString (stdenv.buildPlatform.canExecute stdenv.hostPlatform) ''
    for shell in bash zsh fish; do
      "$out/bin/opencode" --completions "$shell" >"opencode.$shell"
      installShellCompletion --cmd opencode "--$shell" "opencode.$shell"
    done
  '';

  doInstallCheck = true;
  nativeInstallCheckInputs = [ versionCheckHook ];
  versionCheckKeepEnvironment = [
    "HOME"
    "OPENCODE_DISABLE_MODELS_FETCH"
  ];
  passthru = {
    upstreamVersion = source.version;
    jsonschema = lib.genAttrs [ "cli" "config" "theme" ] (
      name: "${finalAttrs.finalPackage}/share/${name}.json"
    );
    updateScript = lib.getExe (
      callPackage ../../../github-release-update.nix {
        inherit repo;
        pname = "opencode";
        # The same repository publishes separate process-daemon releases
        searchReleases = true;
        # Upstream publishes generated schemas at mutable URLs, not in the archive
        extraInputs = [ curl ];
        beforeCommit = ''
          version=$(jq -r .version "$tmp/source.json")
          schema() {
            curl -fsSL "$2" | jq -ce 'select(."$schema" and .type == "object")' >"$tmp/$1.json"
          }
          schema cli https://opencode.ai/v2/cli.json
          schema config https://opencode.ai/config.json
          schema theme "https://raw.githubusercontent.com/${repo}/v$version/services/site/public/v1/docs/theme.json"
          mv "$tmp"/{cli,config,theme}.json schemas/
        '';
      }
    );
  };
  meta = {
    inherit (opencode.meta)
      description
      homepage
      license
      mainProgram
      maintainers
      ;
    changelog = "${release}/tag/v${source.version}";
    platforms = lib.attrNames source.platforms;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
})
