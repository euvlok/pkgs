{
  autoPatchelfHook,
  callPackage,
  fetchurl,
  lib,
  makeWrapper,
  ncurses,
  python314,
  stdenv,
  xz,
  zlib,
  zstd,
}:
let
  source = lib.importJSON ./source.json;
  inherit (stdenv.hostPlatform) isDarwin isLinux system;
  platform = source.platforms.${system};
  repo = "llvm/llvm-project";
  tagPrefix = "llvmorg-";
in
stdenv.mkDerivation {
  pname = "lldb-mcp-launcher";
  inherit (source) version;
  src = fetchurl {
    url = "https://github.com/${repo}/releases/download/${tagPrefix}${source.version}/${platform.asset}";
    inherit (platform) sha256;
  };

  strictDeps = true;
  dontUnpack = true;
  dontBuild = true;
  dontFixup = isDarwin;
  dontStrip = true;
  nativeBuildInputs = [
    makeWrapper
    zstd
  ]
  ++ lib.optional isLinux autoPatchelfHook;
  buildInputs = lib.optionals isLinux [
    # The release links against NCURSES6, not the wide-character NCURSESW6 ABI
    (ncurses.override {
      unicodeSupport = false;
      withTermlib = true;
    })
    python314
    stdenv.cc.cc.lib
    xz
    zlib
  ];

  installPhase = ''
    runHook preInstall

    # LLVM uses a 1 GiB zstd window; extract only the debugger and its resources
    mkdir -p "$out/libexec/llvm"
    zstd -dc --long=30 "$src" | tar -xf - -C "$out/libexec/llvm" --strip-components=1 --wildcards \
      '*/bin/lldb' '*/bin/lldb-mcp' '*/bin/lldb-server' '*/bin/lldb-argdumper' \
      '*/lib/liblldb*' '*/lib/clang/*/include' \
      ${if isDarwin then "'*/bin/debugserver'" else "'*/lib/python*/site-packages/lldb'"}
    makeWrapper "$out/libexec/llvm/bin/lldb-mcp" "$out/bin/lldb-mcp-launcher" \
      --set LLDB_EXE_PATH "$out/libexec/llvm/bin/lldb"

    runHook postInstall
  '';

  passthru = {
    upstreamVersion = source.version;
    updateScript = lib.getExe (
      callPackage ../../../github-release-update.nix {
        inherit repo tagPrefix;
        pname = "lldb-mcp-launcher";
        searchReleases = true;
      }
    );
  };
  meta = {
    description = "Launcher for LLDB's built-in MCP stdio bridge";
    homepage = "https://lldb.llvm.org/use/mcp.html";
    license = lib.licenses.asl20;
    mainProgram = "lldb-mcp-launcher";
    platforms = lib.attrNames source.platforms;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
