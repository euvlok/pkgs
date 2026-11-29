/*
  Default entry point for non-flake usage (nix-build, nix-env, etc.).

  Imports nixpkgs and extends it with our overlay packages.
*/

{
  system ? builtins.currentSystem,
  nixpkgsPath ? <nixpkgs>,
  crossSystem ? { inherit system; },
  config ? { },
  overlays ? [ ],
  crossOverlays ? [ ],
  ...
}:

let
  nixpkgs = import nixpkgsPath {
    inherit
      system
      crossSystem
      config
      overlays
      crossOverlays
      ;
  };
  overlay = import ./pkgs/top-level/by-name-overlay.nix {
    baseDirectory = ./pkgs/by-name;
    inherit (nixpkgs) lib;
  };
in
nixpkgs.extend overlay
