# A flake whose packages are fake store paths, which pins.nix doesn't build.
{
  outputs = _: {
    packages = builtins.listToAttrs (
      map
        (system: {
          name = system;
          value.hello = {
            outputs = [ "out" ];
            out.outPath = "/nix/store/00000000000000000000000000000000-hello-${system}";
          };
        })
        [
          "x86_64-linux"
          "aarch64-linux"
          "aarch64-darwin"
        ]
    );
  };
}
