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
    flake = "//nix:flake.nix",
    flake_lock = "//nix:flake.lock",
    pins = "//nix:pins.json",
)
flake_pins.package(
    name = "hello",
    binaries = ["hello"],
    flake = "tools",
)
use_repo(flake_pins, "tools")
```

`nix/BUILD.bazel`:

```starlark
load("@flake_pins//:flake_pins.bzl", "flake_pins")

flake_pins(
    name = "pins",
    flake = "flake.nix",
    flake_lock = "flake.lock",
)
```

`.bazelrc`:

```
# Generating the pins runs `nix`, which isn't on the default PATH of actions.
common --action_env=PATH
```

`@tools` is the hub repository of the flake. `@tools//hello` is a
`native_binary` of `bin/hello` in the `hello` package of the flake. Each package
is a repository of its own, which is fetched only when one of its targets is
used, and the hub aliases its targets.

Pass `build_file_content` instead of `binaries` for other targets; the contents
of the package are at the root of its repository. `targets` lists the targets
that the hub aliases, by default the target named after the package.

The name of a flake is the name of its hub repository, which must be unique
across modules that use the extension.

nixpkgs splits most libraries into several outputs, e.g. headers in `dev` and
shared libraries in `out`. With several `outputs`, each output is a directory
named after it. `@tools//zlib` is this `cc_library`:

```starlark
flake_pins.package(
    name = "zlib",
    build_file_content = """
cc_library(
    name = "zlib",
    srcs = glob(["out/lib/libz.*"]),
    hdrs = glob(["dev/include/*.h"]),
    includes = ["dev/include"],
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

After changing the flake, update the pins:

```sh
bazel run //nix:pins.update
```

`//nix:pins_test` fails if the pins are stale. Run it in CI; it evaluates the
flake for every system it lists.

With `--repo_env=FLAKE_PINS_REQUIRE_PINS=1`, a repository fails instead of
building its package from the flake, e.g. to check in CI that every package is
fetched from its pin.

## Details

- The pins are a hash of the files of the flake and the store path of each
  output of each package in the `packages` output for each system. The
  extension compares the hash with the files in a single `nix eval`, and passes
  each repository the store paths of its outputs for the current system.
- If a flake reads other files, e.g. a `path:` input or an imported `.nix` file,
  list them in `data` of both the `flake` tag and the `flake_pins` macro. They
  must be in the package of `flake.nix`. The hash covers them, and they are
  copied when building from the flake.
- Every package must evaluate for every system the flake lists.
- Pins are fetched from the substituters in `nix.conf`. `nix_options` of the
  `flake` tag passes other options to `nix build`, e.g.
  `["--option", "extra-substituters", "https://<cache>"]`. The Nix daemon
  ignores some settings, with a warning, unless the user is in `trusted-users`.
- `nix` must be on the `PATH`, with the `nix-command` and `flakes` features,
  which `flake_pins` enables on the command line.
