{
  _7zz,
  makeShellWrapper,
  wrapperFlags,
}:

finalAttrs:
let
  inherit (finalAttrs.meta) mainDarwinApp mainProgram;
in
{
  nativeBuildInputs = [
    _7zz
    makeShellWrapper
  ];
  sourceRoot = "Helium";

  # Preserve the upstream app bundle's code signature
  dontFixup = true;

  installPhase = ''
    runHook preInstall

    mkdir -p "$out/Applications" "$out/bin"
    mv "${mainDarwinApp}" "$out/Applications/"
    makeShellWrapper "$out/Applications/${mainDarwinApp}/Contents/MacOS/Helium" \
      "$out/bin/${mainProgram}" ${wrapperFlags}

    runHook postInstall
  '';
}
