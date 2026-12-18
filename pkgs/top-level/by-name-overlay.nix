# Type: { baseDirectory, lib } -> Overlay
{ baseDirectory, lib, ... }:
let
  packageFiles = import ./by-name-files.nix { inherit baseDirectory lib; };
in
final: prev:
builtins.mapAttrs (
  name: file:
  # Resolve dependencies through the final overlay stack, except for a
  # package overriding its own name, which needs the previous derivation
  final.callPackage file (lib.optionalAttrs (prev ? ${name}) { ${name} = prev.${name}; })
) packageFiles
