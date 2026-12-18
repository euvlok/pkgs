{
  lib,
  omp,
  stdenv,
  callPackage,
  fetchurl,
  installShellFiles,
  alsa-lib,
  libpulseaudio,
  pipewire,
  versionCheckHook,
  writableTmpDirAsHomeHook,
  pipewireSupport ? true,
}:
let
  source = lib.importJSON ./source.json;
  inherit (stdenv.hostPlatform) isLinux isMusl system;
  platform = (if isMusl then source.musl else source.platforms).${system};
  patcher = callPackage ../../../bun-patchelf.nix { };

  # The embedded addon dlopens the audio and capture libraries by soname
  runtimeLibs = [
    stdenv.cc.cc.lib
    alsa-lib
    libpulseaudio
  ]
  ++ lib.optional pipewireSupport pipewire;
in
stdenv.mkDerivation {
  inherit (omp) pname;
  inherit (source) version;
  src = fetchurl {
    url = "https://github.com/can1357/oh-my-pi/releases/download/v${source.version}/${platform.asset}";
    inherit (platform) sha256;
  };

  strictDeps = true;
  dontUnpack = true;
  dontConfigure = true;
  dontBuild = true;
  # Preserve the signed Mach-O and the ELF's embedded payload and RPATH
  dontFixup = true;
  nativeBuildInputs = [
    installShellFiles
    writableTmpDirAsHomeHook
  ];

  installPhase = ''
    runHook preInstall
    install -Dm755 "$src" "$out/bin/omp"
    ${lib.optionalString isLinux ''
      # Inherit RPATH for the extracted addon; pre-load the C++ runtime for
      # on-demand inference addons which supply their own RUNPATH
      ${lib.getExe patcher} --set-interpreter '${stdenv.cc.bintools.dynamicLinker}' \
        --force-rpath --set-rpath '${lib.makeLibraryPath runtimeLibs}' \
        ${lib.optionalString (!isMusl) "--add-needed libstdc++.so.6"} "$out/bin/omp"
    ''}
    runHook postInstall
  '';
  postInstall = lib.optionalString (stdenv.buildPlatform.canExecute stdenv.hostPlatform) ''
    for shell in bash zsh fish; do
      "$out/bin/omp" completions "$shell" >"omp.$shell"
      installShellCompletion --cmd omp "--$shell" "omp.$shell"
    done
  '';

  doInstallCheck = true;
  nativeInstallCheckInputs = [ versionCheckHook ];
  passthru = {
    upstreamVersion = source.version;
    updateScript = lib.getExe (
      callPackage ../../../github-release-update.nix {
        pname = "omp";
        repo = "can1357/oh-my-pi";
      }
    );
  };
  meta = {
    inherit (omp.meta)
      description
      homepage
      license
      mainProgram
      maintainers
      ;
    changelog = "https://github.com/can1357/oh-my-pi/releases/tag/v${source.version}";
    platforms = builtins.attrNames source.platforms;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
