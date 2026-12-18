{
  lib,
  callPackage,
  stdenvNoCC,
  fetchurl,
  commandLineArgs ? "",
}:

let
  inherit (stdenvNoCC.hostPlatform) isDarwin system;
  inherit (lib.importJSON ./source.json) platforms;
  source = platforms.${system} or (throw "helium-browser: unsupported system ${system}");
  repo = if isDarwin then "helium-macos" else "helium-linux";
  platformAttrs = callPackage (if isDarwin then ./darwin.nix else ./linux.nix) {
    wrapperFlags = lib.escapeShellArgs [
      "--add-flags"
      commandLineArgs
      "--add-flags"
      "--extension-mime-request-handling=always-prompt-for-install"
    ];
  };
in
stdenvNoCC.mkDerivation (
  finalAttrs:
  {
    pname = "helium-browser";
    inherit (source) version;
    src = fetchurl { inherit (source) url hash; };

    strictDeps = true;
    dontConfigure = true;
    dontBuild = true;

    postInstall = ''
      ln -s "${finalAttrs.meta.mainProgram}" "$out/bin/helium"
    '';

    passthru = {
      updateScript = lib.getExe (callPackage ./update.nix { });
      upstreamVersion = finalAttrs.version;
    };

    meta = {
      description = "Private, fast, and honest web browser based on ungoogled-chromium";
      homepage = "https://helium.computer";
      changelog = "https://github.com/imputnet/${repo}/releases/tag/${finalAttrs.version}";
      license = lib.licenses.gpl3Only;
      mainProgram = finalAttrs.pname;
      mainDarwinApp = "Helium.app";
      platforms = builtins.attrNames platforms;
      sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
      maintainers = with lib.maintainers; [ FlameFlag ];
    };
  }
  // platformAttrs finalAttrs
)
