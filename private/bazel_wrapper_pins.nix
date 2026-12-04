# Returns the system, and the store paths of `package` and `shellPackage` which
# are encoded in `MODULE.bazel.lock`. Bazel 8.5 and later record the pins as
# facts; earlier versions record them as JSON in the `pins` attribute of the
# repository of the extension.
{
  flakeDir,
  lockfile,
  package,
  shellPackage,
}:
let
  inherit (builtins)
    attrNames
    filter
    fromJSON
    head
    length
    pathExists
    readFile
    ;
  system = builtins.currentSystem;
  hash =
    (builtins.fetchTree {
      type = "path";
      path = flakeDir;
    }).narHash;
  lock = if pathExists lockfile then fromJSON (readFile lockfile) else { };

  isWrapper = key: builtins.match ".*//extensions:bazel_wrapper\\.bzl%bazel_wrapper" key != null;
  wrapperValues = set: map (key: set.${key}) (filter isWrapper (attrNames set));

  fromFacts = map (entry: entry.${hash} or null) (wrapperValues (lock.facts or { }));
  fromSpecs = map (
    extension:
    let
      pins = fromJSON (
        extension.general.generatedRepoSpecs.flake_pins_bazel_wrapper.attributes.pins or "null"
      );
    in
    if pins != null && pins.hash == hash then pins else null
  ) (wrapperValues (lock.moduleExtensions or { }));
  candidates = if fromFacts != [ ] then fromFacts else fromSpecs;

  paths = map (pins: if pins == null then { } else pins.paths.${system} or { }) candidates;
  systemPaths =
    if paths == [ ] then
      { }
    else
      head (
        (
          if length paths > 1 then
            builtins.trace "warning: ${lockfile} has more than one entry of the bazel_wrapper extension. This should never happen. Please report it at https://github.com/oliverlee/flake_pins/issues. Using the first entry."
          else
            (x: x)
        )
          paths
      );
  out = name: if name == "" then "" else systemPaths.${name}.out or "";
in
builtins.concatStringsSep ";" [
  system
  (out package)
  (out shellPackage)
]
