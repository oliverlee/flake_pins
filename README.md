# flake_pins

A Bazel module extension that provides the packages of a Nix flake as
repositories. It fetches each package from its pinned store path in a binary
cache, without evaluating the flake, and builds the package from the flake only
when its pin is stale or can't be fetched.

Evaluating a flake that uses nixpkgs first fetches the nixpkgs source, which
takes 10-20 s on a fresh machine such as a CI runner.
[`rules_nixpkgs`](https://github.com/tweag/rules_nixpkgs) evaluates nixpkgs for
every package. `flake_pins` records the store path of each package for each
system in a pins file, and evaluates the flake only to regenerate the pins.
[Devbox](https://jetify.com/blog/how-we-sped-up-nix-package-installs-in-devbox)
uses the same approach.

## Usage

`MODULE.bazel`:

```starlark
bazel_dep(name = "flake_pins", version = "...")

flake_pins = use_extension("@flake_pins//:extensions.bzl", "flake_pins")
flake_pins.flake(
    name = "tools",
    flake = "//nix:flake/flake.nix",
    flake_lock = "//nix:flake/flake.lock",
    pins = "//nix:pins.json",
)
flake_pins.package(
    name = "hello",
    binaries = ["hello"],
    flake = "tools",
)
use_repo(flake_pins, "hello")
```

`nix/BUILD.bazel`:

```starlark
load("@flake_pins//:flake_pins.bzl", "flake_pins")

flake_pins(
    name = "pins",
    flake = "flake/flake.nix",
    flake_lock = "flake/flake.lock",
    tags = ["manual"],
)
```

The flake is the directory `nix/flake/`, and the pins are outside it:

```
nix/
├── BUILD.bazel
├── pins.json
└── flake/
    ├── flake.lock
    ├── flake.nix
    └── packages.nix
```

`.bazelrc`:

```
# Generating the pins runs `nix`, which isn't on the default PATH of actions.
common --action_env=PATH
```

`@hello` is a `native_binary` of `bin/hello` in the `hello` package of the
flake. Pass `build_file_content` instead of `binaries` for other targets.

A package with several programs lists each one in `binaries`. `package` names
the package of the flake when it differs from `name`:

```starlark
flake_pins.package(
    name = "diff",
    binaries = [
        "cmp",
        "diff",
    ],
    flake = "tools",
    package = "diffutils",
)
```

`@diff` is `diff`, and `@diff//:cmp` is `cmp`.

nixpkgs splits most libraries into several outputs, e.g. headers in `dev` and
shared libraries in `out`. Like `nix build`, the contents of `out` are at the
root of the repository, and every other output is a directory named after it:

```starlark
flake_pins.package(
    name = "zlib",
    build_file_content = """
filegroup(
    name = "headers",
    srcs = glob(["dev/include/*.h"]),
    visibility = ["//visibility:public"],
)

filegroup(
    name = "libraries",
    srcs = glob(["lib/libz.*"]),
    visibility = ["//visibility:public"],
)
""",
    flake = "tools",
    outputs = [
        "out",
        "dev",
    ],
)
```

A repository that the extension creates can only load rulesets that
`flake_pins` depends on. To load another ruleset in `build_file_content`, e.g.
`rules_cc`, declare the repository with `use_repo_rule`, which resolves loads
with the repository mapping of your module:

```starlark
flake_package = use_repo_rule("@flake_pins//:flake_package.bzl", "flake_package")

flake_package(
    name = "zlib",
    build_file_content = """
load("@rules_cc//cc:cc_library.bzl", "cc_library")

cc_library(
    name = "zlib",
    srcs = glob(["lib/libz.*"]),
    hdrs = glob(["dev/include/*.h"]),
    includes = ["dev/include"],
    visibility = ["//visibility:public"],
)
""",
    flake = "//nix:flake/flake.nix",
    outputs = [
        "out",
        "dev",
    ],
    package = "zlib",
    pins = "//nix:pins.json",
)
```

`@zlib` is the `cc_library`.

After changing the flake, update the pins:

```sh
bazel run //nix:pins.update
```

`//nix:pins_test` fails if the pins are stale. It evaluates the flake for every
system the flake lists, which fetches the flake's inputs, e.g. nixpkgs. It's
typical to specify the `manual` tag and run `pins_test` as a separate CI step,
e.g. `bazel test //nix:pins_test`.

## Details

- The pins are the NAR hash of the flake directory and the store path of each
  output of each package in the `packages` output for each system. Nix copies
  the whole directory of a `path:` flake to the store and identifies it by the
  same hash. Each repository compares the hash with the directory in a
  `nix eval` that doesn't evaluate the flake, and refetches when a file in the
  directory changes.
- The flake directory should be a subdirectory of a Bazel package, without a
  `BUILD.bazel` file or the pins. A file in the directory changes the hash, and
  the `flake_pins` macro hashes only the files of its own package.
- Every package must evaluate for every system the flake lists.
- `nix` must be on the `PATH`, with the `nix-command` and `flakes` features,
  which `flake_pins` enables on the command line.
