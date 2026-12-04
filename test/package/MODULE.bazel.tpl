bazel_dep(name = "flake_pins")
local_path_override(
    module_name = "flake_pins",
    path = "..",
)

nix_packages = use_extension("@flake_pins//extensions:nix_packages.bzl", "nix_packages")
nix_packages.flake(
    name = "test",
    flake_file = "//:flake/flake.nix",
    nix_config = {
        "extra-substituters": "https://oliverlee.cachix.org",
        "extra-trusted-public-keys": "oliverlee.cachix.org-1:58fy+wCReIwjmQiTslvrmWkNrQwbhpuoqqelrwGyzf8=",
    },
)
nix_packages.package(
    name = "package",
    build_file_content = 'exports_files(["{FILE}"])',
    flake = "test",
    outputs = ["{OUTPUT}"],
    package = "{PACKAGE}",
    targets = ["{FILE}"],
)
use_repo(nix_packages, "test")
