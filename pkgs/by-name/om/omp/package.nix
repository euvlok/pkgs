{
  lib,
  omp,
  stdenv,
  buildPackages,
  callPackage,
  fetchurl,
  installShellFiles,
  alsa-lib,
  libpulseaudio,
  pipewire,
  versionCheckHook,
  writableTmpDirAsHomeHook,
  forUpdate ? false,
  pipewireSupport ? null,
}:
let
  source = lib.importJSON ./source.json;
  inherit (stdenv.hostPlatform) isLinux system;
  platform = source.platforms.${system};

  # Older patchelf leaves Bun's DT_VERDEF pointing at the old section, causing
  # glibc to crash before main (NixOS/patchelf#664)
  patcher =
    if lib.versionAtLeast buildPackages.patchelf.version "0.19.3" then
      buildPackages.patchelf
    else
      buildPackages.patchelf.overrideAttrs (
        finalAttrs: _: {
          version = "0.19.3";
          src = fetchurl {
            url = "https://github.com/NixOS/patchelf/releases/download/${finalAttrs.version}/patchelf-${finalAttrs.version}.tar.bz2";
            hash = "sha256-INviPp28StdpB4qGetACwEKXoGn/k8lftyJC3VXU3W8=";
          };
        }
      );

  # The embedded addon dlopens the audio and capture libraries by soname
  runtimeLibs = [
    stdenv.cc.cc.lib
    alsa-lib
    libpulseaudio
  ]
  ++ lib.optional (pipewireSupport == null || pipewireSupport) pipewire;

  standalone = stdenv.mkDerivation {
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
          --add-needed libstdc++.so.6 "$out/bin/omp"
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
  };
  baseOmp =
    if
      source.platforms ? ${system}
      && !stdenv.hostPlatform.isMusl
      && (forUpdate || lib.versionOlder omp.version source.version)
    then
      standalone
    else if pipewireSupport == null then
      omp
    else
      omp.override { inherit pipewireSupport; };
in
baseOmp.overrideAttrs (prevAttrs: {
  passthru = (prevAttrs.passthru or { }) // {
    upstreamVersion = source.version;
    updateScript = lib.getExe (callPackage ./update.nix { });
  };
})
