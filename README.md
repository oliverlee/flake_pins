# flake_pins

A Bazel module extension that provides the packages of a Nix flake as
repositories. It fetches each package from its pinned store path in a binary
cache, without evaluating the flake, and builds the package from the flake only
when its pin is stale or can't be fetched.

Evaluating a flake that uses nixpkgs first fetches the nixpkgs source, which
takes 10-20 s on a fresh machine such as a CI runner.
[`rules_nixpkgs`](https://github.com/tweag/rules_nixpkgs) evaluates nixpkgs for
every package. `flake_pins` records the store path of each package for each
system in `MODULE.bazel.lock`, and evaluates the flake only after a file in the
flake directory changes.
[Devbox](https://jetify.com/blog/how-we-sped-up-nix-package-installs-in-devbox)
uses the same approach.

## Usage

`MODULE.bazel`:

```starlark
bazel_dep(name = "flake_pins", version = "...")

flake_pins = use_extension("@flake_pins//:extensions.bzl", "flake_pins")
flake_pins.flake(
    name = "nixpkgs",
    flake_file = "//nix:flake/flake.nix",
)
flake_pins.package(
    name = "hello",
    binaries = ["hello"],
    flake = "nixpkgs",
)
use_repo(flake_pins, "nixpkgs")
```

`@nixpkgs` is the hub repository of the flake, and `@nixpkgs//hello` is a
`native_binary` of `bin/hello` in the `hello` package of the flake. Each package
is a repository of its own, which is fetched only when one of its targets is
used, and the hub repository aliases its targets with
[`alias`](https://bazel.build/reference/be/general#alias). The name of a flake
is the name of its hub repository, which must be unique across the modules that
use the extension.

nixpkgs splits most libraries into several outputs, e.g. headers in `dev` and
shared libraries in `out`. Like `nix build`, the contents of `out` are at the
root of the repository, and every other output is a directory named after it.

For targets other than binaries, specify the `BUILD` file content of a package
with `build_file_content`, and list the targets for the hub repository to alias
in `targets`. To load rulesets in `build_file_content`, e.g. `rules_cc`, inject
them into the extension with
[`inject_repo`](https://bazel.build/rules/lib/globals/module#inject_repo). This
can only be used in the root module.

```starlark
flake_pins.package(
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
    flake = "nixpkgs",
    outputs = [
        "out",
        "dev",
    ],
    targets = ["zlib"],
)
inject_repo(flake_pins, "rules_cc")
```

`@nixpkgs//zlib` is the `cc_library`.

`repo_name` names the repository of a package, e.g. `repo_name = "zlib"` for
`use_repo(flake_pins, "zlib")`. The hub repository still aliases `targets`,
which may then be empty. Like the name of a flake, `repo_name` must be unique
across the modules that use the extension.

The extension evaluates the flake for every system it lists and records the
store paths in `MODULE.bazel.lock` as
[facts](https://bazel.build/external/extension), keyed by the NAR hash of the
flake directory. After changing the flake, any Bazel command updates the
lockfile, and `--lockfile_mode=error`, e.g. in CI, fails if the recorded store
paths are stale. Facts are introduced in Bazel 8.5. Earlier versions record the
store paths with the repositories that the extension generates.

## Details

- The facts are the NAR hash of the flake directory and the store path of each
  output of each package in the `packages` output for each system. Nix copies
  the whole directory of a `path:` flake to the store and identifies it by the
  same hash. Before fetching, each repository checks that the flake directory
  still has the recorded hash, which doesn't evaluate the flake. If the hash
  differs, the repository builds the package from the flake.
- `flake_file` must be named `flake.nix`. Every file in its directory, e.g. a
  `BUILD.bazel` file, is part of the flake and changes the hash.
- Every package must evaluate for every system the flake lists.
- `nix` must be on the `PATH`, with the `nix-command` and `flakes` features.
- With `--repo_env=FLAKE_PINS_VERBOSE=1`, each repository prints whether it
  fetches or builds each output, e.g. the binary cache that Nix copies a store
  path from, or why the store path can't be fetched.
- With `--repo_env=FLAKE_PINS_REQUIRE_CACHE_FETCH=1`, a repository fails
  instead of building an output from the flake, e.g. to require in CI that
  every output is fetched from a binary cache.
