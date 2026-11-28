# Pins of a flake: the store path of each output of each package for each
# system, and the NAR hash of the flake directory, which detects stale pins. Nix
# identifies a `path:` flake by the same hash.
let
  # `dir` must be a path without symlinks.
  narHash =
    dir:
    (builtins.fetchTree {
      type = "path";
      path = dir;
    }).narHash;

  # The store path of each output of `package`.
  outputPaths =
    package:
    builtins.listToAttrs (
      map (output: {
        name = output;
        value = package.${output}.outPath;
      }) (package.outputs or [ "out" ])
    );

  # The directories and files in `dir`, including `dir`.
  tree =
    dir:
    let
      entries = builtins.readDir dir;
      subtrees = map (
        name:
        let
          path = "${dir}/${name}";
        in
        if entries.${name} == "directory" then
          tree path
        else
          {
            dirs = [ ];
            files = [ path ];
          }
      ) (builtins.attrNames entries);
    in
    {
      dirs = [ dir ] ++ builtins.concatMap (subtree: subtree.dirs) subtrees;
      files = builtins.concatMap (subtree: subtree.files) subtrees;
    };
in
{
  # The NAR hash of the flake directory `dir`, and the directories and files in
  # it, which the extension watches.
  scan = dir: tree dir // { hash = narHash dir; };

  # The pins of the flake in `dir`.
  pins = dir: {
    hash = narHash dir;
    paths = builtins.mapAttrs (
      _system: builtins.mapAttrs (_package: outputPaths)
    ) (builtins.getFlake "path:${dir}").packages;
  };

  # The pinned store path of each output of `package` for this system. Throws if
  # the pins in `pinsFile` are stale or don't pin `package` for this system.
  paths =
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
