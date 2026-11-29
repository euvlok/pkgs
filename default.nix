/*
  Default entry point for non-flake usage (nix-build, nix-env, etc.).

  Imports nixpkgs and extends it with our overlay packages.
*/

{
  system ? builtins.currentSystem,
  nixpkgsPath ?
    let
      lock = builtins.fromJSON (builtins.readFile ./flake.lock);
      pin = lock.nodes.${lock.nodes.${lock.root}.inputs.nixpkgs}.locked;
    in
    builtins.fetchTarball {
      url = "https://github.com/${pin.owner}/${pin.repo}/archive/${pin.rev}.tar.gz";
      sha256 = pin.narHash;
    },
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
