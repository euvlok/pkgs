let
  flake = builtins.getFlake (toString ../.);
  inherit (flake.inputs.nixpkgs) lib;
  files = import ../pkgs/top-level/by-name-files.nix {
    baseDirectory = ../pkgs/by-name;
    inherit lib;
  };
  names = builtins.attrNames files;
  requested = builtins.filter (s: builtins.isString s && s != "") (
    builtins.split "[,[:space:]]+" (builtins.getEnv "PACKAGES")
  );
  unknown = lib.subtractLists names requested;
  changed = map (path: builtins.elemAt (lib.splitString "/" path) 3) (
    builtins.fromJSON (builtins.getEnv "CHANGED_FILES")
  );
  roots =
    if requested == [ ] then
      builtins.filter (name: files ? ${name}) changed
    else if unknown != [ ] then
      throw "Unknown package(s): ${lib.concatStringsSep ", " unknown}"
    else
      requested;

  # Invert callPackage arguments so a change also builds its local consumers
  dependents = lib.zipAttrs (
    lib.mapAttrsToList (
      key: file: builtins.mapAttrs (_: _: { inherit key; }) (builtins.functionArgs (import file))
    ) files
  );
  closure = builtins.genericClosure {
    startSet = map (key: { inherit key; }) roots;
    operator = { key }: dependents.${key} or [ ];
  };
  selected =
    if builtins.elem "all" requested then
      names
    else
      builtins.sort builtins.lessThan (map (p: p.key) closure);
  buildsFor =
    platform: system:
    let
      pkgs = flake.legacyPackages.${system};
      packages = builtins.filter (
        name: lib.meta.availableOn pkgs.stdenv.hostPlatform pkgs.${name}
      ) selected;
    in
    {
      inherit platform packages;
    };
in
{
  matrix = builtins.filter (build: build.packages != [ ]) [
    (buildsFor "linux" "x86_64-linux")
    (buildsFor "darwin" "aarch64-darwin")
  ];
  packages = map (name: flake.legacyPackages.${builtins.currentSystem}.${name}) (
    builtins.fromJSON (builtins.getEnv "PACKAGES_JSON")
  );
}
