{
  description = "development tools for flake_pins";

  inputs = {
    bazel-wrapper.url = "path:./bazel-wrapper";
    nixpkgs.follows = "bazel-wrapper/nixpkgs";
  };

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
          inherit (pkgs) cachix nixfmt-tree;
        }
      );
    };
}
