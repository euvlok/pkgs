{
  lib,
  stdenvNoCC,
  bun,
  buildBunPackage,
  importBunLock,
  git,
  nix,
}:
buildBunPackage {
  pname = "eupkgs-scripts";
  version = "0.0.0";
  src = lib.fileset.toSource {
    root = ../../.;
    fileset = lib.fileset.unions [
      ../../package.json
      ../../bun.lock
      (lib.fileset.fileFilter (file: file.hasExt "ts" || file.hasExt "nix") ../.)
    ];
  };
  # Renovate updates bun.lock; use its individual integrity hashes directly
  bunDeps = importBunLock { src = ../../.; };
  bunInstallFlags = [
    "--production"
    "--omit=peer"
  ];
  installPhase = ''
    runHook preInstall
    mkdir -p "$out/share/eupkgs" "$out/bin"
    cp -R dist/. "$out/share/eupkgs/"
    for command in update status gen-pkg-table; do
      cat > "$out/bin/$command" <<SCRIPT
    #!${stdenvNoCC.shell}
    export PATH="${
      lib.makeBinPath [
        bun
        git
        nix
      ]
    }:\$PATH"
    exec ${lib.getExe bun} "$out/share/eupkgs/$command.js" "\$@"
    SCRIPT
      chmod +x "$out/bin/$command"
    done
    runHook postInstall
  '';
  meta = {
    description = "Bun TypeScript helpers for the eupkgs flake";
    license = lib.licenses.mit;
    platforms = lib.platforms.unix;
  };
}
