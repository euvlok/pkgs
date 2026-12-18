{
  fetchurl,
  lib,
  nix-update-script,
  vscode-utils,
}:

let
  source = lib.importJSON ./source.json;
in
vscode-utils.buildVscodeExtension {
  pname = "cline-ai";
  inherit (source) version;

  src = fetchurl {
    url = "https://github.com/cline/cline/releases/download/v${source.version}/cline-${source.version}.vsix";
    inherit (source) hash;
  };

  vscodeExtPublisher = "saoudrizwan";
  vscodeExtName = "claude-dev";
  vscodeExtUniqueId = "saoudrizwan.claude-dev";

  passthru = {
    updateScript = nix-update-script {
      extraArgs = [
        # Keep full tags so SDK releases like sdk/sdk/v0.2.3 cannot match
        "--use-github-releases"
        "--github-releases-limit=100"
        "--version-regex=^v([0-9]+[.][0-9]+[.][0-9]+)$"
        "--override-filename"
        (toString ./source.json)
      ];
    };
    upstreamVersion = source.version;
  };

  meta = {
    description = "Autonomous coding agent for VS Code";
    homepage = "https://github.com/cline/cline";
    downloadPage = "https://marketplace.visualstudio.com/items?itemName=saoudrizwan.claude-dev";
    license = lib.licenses.asl20;
    platforms = lib.platforms.unix;
    sourceProvenance = with lib.sourceTypes; [ binaryBytecode ];
  };
}
