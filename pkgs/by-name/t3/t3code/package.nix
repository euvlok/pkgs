{
  lib,
  stdenv,
  callPackage,
  fetchurl,
  t3code,
  codex,
  installShellFiles,
  makeWrapper,
  versionCheckHook,
  unzip,
  autoPatchelfHook,
  dpkg,
  wrapGAppsHook3,
  alsa-lib,
  at-spi2-atk,
  cairo,
  cups,
  dbus,
  expat,
  glib,
  gtk3,
  gtk4,
  libdrm,
  libgbm,
  libGL,
  libnotify,
  libpulseaudio,
  libsecret,
  libx11,
  libxcb,
  libxcomposite,
  libxdamage,
  libxext,
  libxfixes,
  libxkbcommon,
  libxrandr,
  nspr,
  nss,
  pango,
  pipewire,
  systemd,
  vulkan-loader,
  channel ? "stable",
}:

assert lib.elem channel [
  "stable"
  "nightly"
];
let
  inherit (stdenv.hostPlatform) isDarwin isLinux system;
  nightly = channel == "nightly";
  pname = if nightly then "t3code-nightly" else "t3code";
  appName = if nightly then "T3 Code (Nightly)" else "T3 Code (Beta)";
  repo = "pingdotgg/t3code";
  source = lib.importJSON (if nightly then ../t3code-nightly/source.json else ./stable.json);
  inherit (source) version;
  platform = source.platforms.${system};
  fetchAsset =
    { asset, sha256 }:
    fetchurl {
      url = "https://github.com/${repo}/releases/download/v${version}/${asset}";
      inherit sha256;
    };
  sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  unwrapped = stdenv.mkDerivation {
    pname = "${pname}-unwrapped";
    inherit version;
    outputs = [
      "out"
      "monitor"
    ];
    src = fetchAsset platform.cli;
    desktop = fetchAsset platform.desktop;

    strictDeps = true;
    dontUnpack = true;
    dontConfigure = true;
    dontBuild = true;
    # Keep upstream signatures and the CLI's embedded Node executable payload
    dontFixup = isDarwin;
    dontStrip = true;
    dontPatchELF = true;
    dontWrapGApps = true;
    nativeBuildInputs = [
      installShellFiles
      makeWrapper
    ]
    ++ lib.optional isDarwin unzip
    ++ lib.optionals isLinux [
      autoPatchelfHook
      dpkg
      wrapGAppsHook3
    ];
    buildInputs = lib.optionals isLinux [
      stdenv.cc.cc.lib
      alsa-lib
      at-spi2-atk
      cairo
      cups
      dbus
      expat
      glib
      gtk3
      libgbm
      libsecret
      libx11
      libxcb
      libxcomposite
      libxdamage
      libxext
      libxfixes
      libxkbcommon
      libxrandr
      nspr
      nss
      pango
      systemd
      vulkan-loader
    ];
    # Electron loads these libraries on demand
    runtimeDependencies = lib.optionals isLinux [
      gtk4
      libdrm
      libGL
      libnotify
      libpulseaudio
      pipewire
      vulkan-loader
    ];

    installPhase = ''
      runHook preInstall

      cli="$out/libexec/cli"
      mkdir -p "$out/bin" "$cli" "$monitor/bin"
      tar -xzf "$src" --strip-components=1 -C "$cli"
      ln -s "$cli/t3" "$out/bin/t3"
      sidecar=("$cli"/resource-monitor/*/t3-resource-monitor)
      mv "$sidecar" "$monitor/bin/"
      ln -s "$monitor/bin/t3-resource-monitor" "$sidecar"
    ''
    + lib.optionalString isDarwin ''
      unzip -q "$desktop" -d "$out/libexec"
      makeWrapper "$out/libexec/${appName}.app/Contents/MacOS/${appName}" \
        "$out/bin/t3code-desktop" --set T3CODE_DISABLE_AUTO_UPDATE 1
    ''
    + lib.optionalString isLinux ''
      dpkg-deb -x "$desktop" deb
      mv deb/opt/"${appName}" "$out/libexec/desktop"
      mv deb/usr/share "$out/"
      substituteInPlace "$out/share/applications/t3code.desktop" \
        --replace-fail '"/opt/${appName}/t3code"' 't3code-desktop'

      # Both archives also ship musl variants of the glibc native addons
      find "$out" -type f -path '*musl*/*.node' -delete
      rm "$out/libexec/desktop/libvulkan.so.1"
    ''
    + ''
      runHook postInstall
    '';

    postFixup = lib.optionalString isLinux ''
      makeWrapper "$out/libexec/desktop/t3code" "$out/bin/t3code-desktop" \
        --set T3CODE_DISABLE_AUTO_UPDATE 1 "''${gappsWrapperArgs[@]}"
    '';

    # The Linux executable needs its dynamic linker fixed before it can run
    preInstallCheck = ''
      for shell in bash fish zsh; do
        "$out/bin/t3" --completions "$shell" > "t3.$shell"
        installShellCompletion --cmd t3 "t3.$shell"
      done
    '';
    nativeInstallCheckInputs = [ versionCheckHook ];
    doInstallCheck = stdenv.buildPlatform.canExecute stdenv.hostPlatform;
    versionCheckProgram = "${placeholder "out"}/bin/t3";
    versionCheckProgramArg = "--version";

    passthru = {
      upstreamVersion = version;
      updateScript = lib.getExe (
        callPackage ../../../github-release-update.nix {
          inherit pname repo nightly;
          pinFile = if nightly then "source.json" else "stable.json";
        }
      );
    };
    meta = {
      inherit (t3code.meta)
        description
        homepage
        downloadPage
        license
        maintainers
        mainProgram
        ;
      inherit sourceProvenance;
      changelog = "https://github.com/${repo}/releases/tag/v${version}";
      platforms = builtins.attrNames source.platforms;
    };
  };
  wrapped = t3code.override {
    inherit codex;
    t3code-unwrapped = unwrapped;
    t3code-resource-monitor = unwrapped.monitor // {
      meta = unwrapped.meta // {
        mainProgram = "t3-resource-monitor";
      };
    };
  };
in
wrapped.overrideAttrs (prev: {
  inherit pname;
  meta = prev.meta // {
    inherit sourceProvenance;
  };
  # Finder must go through the same wrapper without changing the signed app
  buildCommand =
    prev.buildCommand
    + lib.optionalString isDarwin ''
      app="${unwrapped}/libexec/${appName}.app/Contents"
      launcher="$out/Applications/${appName}.app/Contents"
      mkdir -p "$launcher"/{MacOS,Resources}
      cp "$app/Info.plist" "$launcher/"
      ln -s "$app/Resources/icon.icns" "$launcher/Resources/"
      ln -s "$out/bin/t3code-desktop" "$launcher/MacOS/${appName}"
    '';
})
