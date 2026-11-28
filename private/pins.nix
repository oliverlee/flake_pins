# Pins of a flake: the store path of each package for each system, and the NAR
# hash of the flake directory, which detects stale pins. Nix identifies a
# `path:` flake by the same hash.
let
  # `dir` must be a path without symlinks.
  narHash =
    dir:
    (builtins.fetchTree {
      type = "path";
      path = dir;
    }).narHash;
in
{
  # The pins of the flake in `dir`.
  generate = dir: {
    hash = narHash dir;
    paths = builtins.mapAttrs (
      _system: builtins.mapAttrs (_package: package: package.outPath)
    ) (builtins.getFlake "path:${dir}").packages;
  };

  # The pinned store path of `package` for this system. Throws if the pins in
  # `pinsFile` are stale or don't pin `package` for this system.
  path =
    {
      pinsFile,
      dir,
      package,
    }:
    let
      pins = builtins.fromJSON (builtins.readFile pinsFile);
      system = builtins.currentSystem;
    in
    if pins.hash != narHash dir then
      throw "ignoring stale ${pinsFile}"
    else
      pins.paths.${system}.${package} or (throw "${pinsFile} has no pin of ${package} for ${system}");
}
