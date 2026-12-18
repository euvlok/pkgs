{ repoRoot, nixFile }:
let
  flake = builtins.getFlake repoRoot;
  upstream = import flake.inputs.nixpkgs {
    config.allowUnfree = true;
  };
  inherit (upstream) lib;
  tree = {
    baseDirectory = builtins.toPath (repoRoot + "/pkgs/by-name");
    inherit lib;
  };
  pkgs = upstream.extend (import (repoRoot + "/pkgs/top-level/by-name-overlay.nix") tree);
  files = import (repoRoot + "/pkgs/top-level/by-name-files.nix") tree;
  # Evaluate local pins even when the installed override defers to Nixpkgs
  load =
    name: file:
    let
      args = builtins.functionArgs (import file);
    in
    pkgs.callPackage file (
      lib.optionalAttrs (upstream ? ${name} && args ? ${name}) { ${name} = upstream.${name}; }
      // lib.optionalAttrs (args ? forUpdate) { forUpdate = true; }
    );
  name = baseNameOf (dirOf nixFile);
  pkg = load name (builtins.toPath nixFile);
  spec = pkgs._experimental-update-script-combinators.normalize pkg.passthru.updateScript;
  attrPath = spec.attrPath or name;
  owner = lib.head (lib.splitString "." attrPath);
  target = if owner == name then pkg else load owner files.${owner};
  command = map toString spec.command;
in
{
  inherit pkgs pkg;
  ${owner} = target;
  canUpdate =
    (pkg.type or "") == "derivation"
    && pkgs.lib.meta.availableOn pkgs.stdenv.hostPlatform pkg
    # Batch updates can only verify and commit pins owned by this package
    && owner == name;
  updater = pkgs.writeShellScript "package-update" ''
    exec ${pkgs.lib.escapeShellArgs command} "$@"
  '';
  update = {
    inherit command attrPath;
    inherit (target) name;
    pname = target.pname or owner;
    version = target.version or "";
    homepage = target.meta.homepage or "";
  };
}
