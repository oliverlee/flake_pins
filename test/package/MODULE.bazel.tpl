bazel_dep(name = "flake_pins")
local_path_override(
    module_name = "flake_pins",
    path = "..",
)

flake_pins = use_extension("@flake_pins//:extensions.bzl", "flake_pins")
flake_pins.flake(
    name = "test",
    flake_file = "//:flake/flake.nix",
    nix_options = [
        "--option",
        "extra-substituters",
        "https://oliverlee.cachix.org",
        "--option",
        "extra-trusted-public-keys",
        "oliverlee.cachix.org-1:58fy+wCReIwjmQiTslvrmWkNrQwbhpuoqqelrwGyzf8=",
    ],
)
flake_pins.package(
    name = "package",
    build_file_content = 'exports_files(["{FILE}"])',
    flake = "test",
    outputs = ["{OUTPUT}"],
    package = "{PACKAGE}",
    targets = ["{FILE}"],
)
use_repo(flake_pins, "test")
