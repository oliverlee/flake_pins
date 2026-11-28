{
  description = "packages for the package tests of flake_pins";

  outputs =
    { self }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
      ];

      # A sandbox provides only `/bin/sh`, which may not have `mkdir`: the output
      # is a file, in an output other than `out`.
      package =
        name: content: system:
        derivation {
          inherit name content system;
          builder = "/bin/sh";
          args = [
            "-c"
            "printf %s \"$content\" > $data"
          ];
          outputs = [ "data" ];
        };
    in
    {
      packages = builtins.listToAttrs (
        map (system: {
          name = system;
          value = {
            # `package.bash` writes the name of the test to `name`, and
            # `check.yml` pushes this package for each `fetch_cached` test to
            # oliverlee.cachix.org.
            cached = package "flake-pins-cached" (builtins.readFile ./name) system;
            # `package.bash` writes the time to `timestamp`, so no cache has
            # this package.
            build-test = package "flake-pins-build-test" (builtins.readFile ./timestamp) system;
          };
        }) systems
      );
    };
}
