# flake_pins

A Bazel module extension that provides the packages of a Nix flake as
repositories. It fetches each package from its pinned store path in a binary
cache, without evaluating the flake, and builds the package from the flake only
when its pin is stale or can't be fetched.

Evaluating a flake that uses nixpkgs first fetches the nixpkgs source, which
takes 10-20 s on a fresh machine such as a CI runner. [`rules_nixpkgs`]
evaluates nixpkgs for every package. `flake_pins` records the store path of each
package for each system in `MODULE.bazel.lock`, and evaluates the flake only
after a file in the flake directory changes. [Devbox] uses the same approach.

## Usage

`MODULE.bazel`:

```starlark
bazel_dep(name = "flake_pins", version = "...")

flake_pins = use_extension("@flake_pins//extensions:flake_pins.bzl", "flake_pins")
flake_pins.flake(
    name = "nixpkgs",
    flake_file = "//tools:nix/flake.nix",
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
used, and the hub repository aliases its targets with [`alias`]. The name of a
flake is the name of its hub repository, which must be unique across the modules
that use the extension.

nixpkgs splits most libraries into several outputs, e.g. headers in `dev` and
shared libraries in `out`. Like `nix build`, the contents of `out` are at the
root of the repository, and every other output is a directory named after it.

For targets other than binaries, specify the `BUILD` file content of a package
with `build_file_content`, and list the targets for the hub repository to alias
in `targets`. To load rulesets in `build_file_content`, e.g. `rules_cc`, inject
them into the extension with [`inject_repo`]. This can only be used in the root
module.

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
store paths in `MODULE.bazel.lock` as [facts], keyed by the NAR hash of the
flake directory. After changing the flake, any Bazel command updates the
lockfile, and `--lockfile_mode=error`, e.g. in CI, fails if the recorded store
paths are stale. Facts are introduced in Bazel 8.5. Earlier versions record the
store paths with the repositories that the extension generates.

## Bazel wrapper

`flake_pins` can generate a [`tools/bazel`] script to run Bazel in a hermetic
environment from a flake. Note that `--incompatible_strict_action_env` isn't
hermetic: it sets the `PATH` of actions to a hard-coded value, e.g.
`/bin:/usr/bin:/usr/local/bin` on macOS. The tools in those directories, e.g.
`/bin/bash`, can differ between machines.

`tools/bazel` sets the `PATH` of Bazel to `bin/` of a package of the flake, e.g.
a [`buildEnv`], and writes `.flake_pins/bazelrc`. The rc sets the same `PATH`
for actions, tests, and repository rules, ensuring `PATH` is the same on every
machine of a system. Optionally, the rc sets the shell executable to the `bash`
on that `PATH`. Like the repositories of `flake_pins.package`, the script
fetches the packages from their pinned store paths and builds them from the
flake only when the pins are stale or a store path can't be fetched.

The flake used by `bazel_wrapper.flake` should *differ*  from a flake used by `flake_pins.flake` in order to avoid unnecessary Nix evaluations.

`MODULE.bazel`:

```starlark
bazel_wrapper = use_extension(
    "@flake_pins//extensions:bazel_wrapper.bzl",
    "bazel_wrapper",
    dev_dependency = True,
)
bazel_wrapper.flake(
    flake_file = "//tools:nix/bazel-wrapper/flake.nix",
    shell_executable = "bash",
)
```

`packages.<system>` of the flake:

```nix
{
  default = pkgs.buildEnv {
    name = "bazel-env";
    paths = with pkgs; [
      bash
      coreutils
      findutils
      gawk
      gnugrep
      gnused
      nix
    ];
    pathsToLink = [ "/bin" ];
  };

  inherit (pkgs) bash;
}
```

`tools/BUILD.bazel`:

```starlark
load("@flake_pins//:bazel_wrapper.bzl", "bazel_wrapper")

bazel_wrapper(name = "bazel_wrapper")
```

`.bazelrc`:

```
import %workspace%/.flake_pins/bazelrc
```

`bazel_wrapper` declares two targets, `bazel_wrapper.update` and
`bazel_wrapper.test`.

`bazelisk run //tools:bazel_wrapper.update` writes `tools/bazel` with the pins
of the flake. This needs to be done before adding the `import`, Bazel will fail
if `.flake_pins/bazelrc` doesn't (yet) exist.

`//tools:bazel_wrapper.test` fails if `tools/bazel` is stale or Bazel doesn't
use the options in `.flake_pins/bazelrc`.

- `bin/` of `package` (`default` by default) is the `PATH`. The `PATH` must
  include every tool that Bazel, its actions, and its repository rules use, e.g.
  `nix` for the `flake_pins` extension, `sed`, `grep`, `awk`, and `find` for the
  test runner of Bazel, or a C++ compiler for the autodetected C++ toolchain.
- `shell_executable` names a package of the flake, e.g. `bash`. Bazel uses
  `bin/bash` in that package as its shell executable. 
- If `ld_library_path` is set to `true`, `lib/` of `package` is the
  `LD_LIBRARY_PATH` of actions and repository rules.
- `tools/bazel` writes `.flake_pins/` which contains a `bazelrc` and symlinks to
  the store paths of the packages. Add `.flake_pins/` to `.gitignore`, and to
  `.bazelignore` to keep `//...` from following the symlinks into `/nix/store`.

## Details

- The facts are the NAR hash of the flake directory and the store path of each
  output of each package in the `packages` output for each system. Nix copies
  the whole directory of a `path:` flake to the store and identifies it by the
  same hash. Before fetching, each repository checks that the flake directory
  still has the recorded hash. This check doesn't evaluate the flake. If the
  hash differs, the repository builds the package from the flake.
- `flake_file` must be named `flake.nix`. Every file in its directory, e.g. a
  `BUILD.bazel` file, is part of the flake and changes the hash.
- Every package must evaluate for every system the flake lists.
- `nix` must be on the `PATH`, with the `nix-command` and `flakes` features.
- Remote execution requires the store paths on the executors. Nix executables
  load other store paths, e.g. glibc. These store paths aren't inputs of the
  actions.
- With `--repo_env=FLAKE_PINS_VERBOSE=1`, each repository prints whether it
  fetches or builds each output, e.g. the binary cache that Nix copies a store
  path from, or why the store path can't be fetched.
- With `--repo_env=FLAKE_PINS_REQUIRE_CACHE_FETCH=1`, a repository fails
  instead of building an output from the flake, e.g. to require in CI that
  every output is fetched from a binary cache.

[`rules_nixpkgs`]: https://github.com/tweag/rules_nixpkgs
[Devbox]: https://jetify.com/blog/how-we-sped-up-nix-package-installs-in-devbox
[`alias`]: https://bazel.build/reference/be/general#alias
[`inject_repo`]: https://bazel.build/rules/lib/globals/module#inject_repo
[facts]: https://bazel.build/external/extension
[`tools/bazel`]: https://github.com/bazelbuild/bazelisk#ensuring-that-your-developers-use-bazelisk-rather-than-bazel-directly
[`buildEnv`]: https://nixos.org/manual/nixpkgs/stable/#sec-building-environment
