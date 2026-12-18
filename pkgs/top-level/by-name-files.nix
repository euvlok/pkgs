{ baseDirectory, lib }:
let
  directories = path: lib.filterAttrs (_: type: type == "directory") (builtins.readDir path);
in
lib.concatMapAttrs (
  shard: _:
  let
    dir = baseDirectory + "/${shard}";
  in
  builtins.mapAttrs (name: _: dir + "/${name}/package.nix") (directories dir)
) (directories baseDirectory)
