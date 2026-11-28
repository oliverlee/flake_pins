# Pins of a flake: the store path of each package for each system, and a hash of
# the files of the flake that detects stale pins.
let
  # The hash of `files`, paths relative to the flake directory `dir`. `files`
  # lists flake.nix, flake.lock, and every other file evaluating the flake reads.
  hash =
    { dir, files }:
    builtins.hashString "sha1" (
      builtins.concatStringsSep "\n" (
        map (file: "${file}\n${builtins.readFile "${dir}/${file}"}") (
          builtins.sort builtins.lessThan files
        )
      )
    );

  # The store path of each output of `package`.
  outputPaths =
    package:
    builtins.listToAttrs (
      map (output: {
        name = output;
        value = package.${output}.outPath;
      }) (package.outputs or [ "out" ])
    );
in
{
  # The pins of the flake in `dir`. `dir` must not be or contain a symlink.
  generate =
    { dir, files }:
    {
      hash = hash { inherit dir files; };
      paths = builtins.mapAttrs (
        _system: builtins.mapAttrs (_package: outputPaths)
      ) (builtins.getFlake "path:${dir}").packages;
    };

  # The pinned store path of each output of each package for this system.
  # Throws if the pins in `pinsFile` are stale or don't list this system.
  paths =
    {
      pinsFile,
      dir,
      files,
    }:
    let
      pins = builtins.fromJSON (builtins.readFile pinsFile);
      system = builtins.currentSystem;
    in
    if pins.hash != hash { inherit dir files; } then
      throw "ignoring stale ${pinsFile}"
    else
      pins.paths.${system} or (throw "${pinsFile} has no pins for ${system}");
}
