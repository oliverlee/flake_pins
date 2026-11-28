{
  description = "packages for the flake_pins example";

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
      # packages.nix is a separate file to test that `data` is copied and
      # hashed.
      packages = nixpkgs.lib.genAttrs systems (
        system: import ./packages.nix nixpkgs.legacyPackages.${system}
      );
    };
}
