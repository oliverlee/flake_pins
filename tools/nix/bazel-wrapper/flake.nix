{
  description = "flake defining files needed to bootstrap bazelisk";

  inputs.nixpkgs.url = "github:nixos/nixpkgs/nixos-26.05";

  outputs =
    { nixpkgs, ... }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
      ];
    in
    {
      packages = nixpkgs.lib.genAttrs systems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        {
          inherit (pkgs) bash;

          default = pkgs.buildEnv {
            name = "bazel-env";
            paths = builtins.attrValues {
              inherit (pkgs)
                bash
                coreutils
                findutils
                gawk
                git
                gnugrep
                gnused
                gnutar
                nix
                ;
            };
            pathsToLink = [ "/bin" ];
          };
        }
      );
    };
}
