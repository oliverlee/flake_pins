<!-- Generated with Stardoc: http://skydoc.bazel.build -->

Module extension that provides the packages of a Nix flake as repositories.

`MODULE.bazel`:

```starlark
nix_packages = use_extension("@skyflake//extensions:nix_packages.bzl", "nix_packages")
nix_packages.flake(
    name = "nixpkgs",
    flake_file = "//tools:nix/flake.nix",
)
nix_packages.package(
    name = "hello",
    binaries = ["hello"],
    flake = "nixpkgs",
)
use_repo(nix_packages, "nixpkgs")
```

`tools/nix/flake.nix`:

```nix
{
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
      packages = nixpkgs.lib.genAttrs systems (system: {
        inherit (nixpkgs.legacyPackages.${system}) hello zlib;
      });
    };
}
```

[`example/nix_packages`] is a module that uses the extension.

`@nixpkgs` is the hub repository of the flake, and `@nixpkgs//hello` is a
`native_binary` of `bin/hello` in the `hello` package of the flake. Each package
is a repository of its own, fetched only when one of its targets is used. The
hub repository aliases its targets with [`alias`].

Every file in the flake directory, e.g. a `BUILD.bazel` file next to
`flake.nix`, is part of the flake. Every package must evaluate for every system
listed by the flake.

The name of a flake is the name of its hub repository and must be unique across
the modules that use the extension. A module can give its repositories their own
namespace with `use_extension(..., isolate = True)` and
`--experimental_isolated_extension_usages`.

## Outputs

nixpkgs splits most libraries into several outputs, e.g. headers in `dev` and
shared libraries in `out`. Like `nix build`, the contents of `out` are at the
repository root, and every other output is a directory named after it.

## Custom targets

For targets other than binaries, e.g. libraries, specify the `BUILD` file
content of a package with `build_file_content`, and list the targets for the
hub repository to alias in `targets`. To load rulesets in `build_file_content`,
e.g. `rules_cc`, inject them into the extension with [`inject_repo`]. Only the
root module can use `inject_repo`.

```starlark
nix_packages.package(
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
inject_repo(nix_packages, "rules_cc")
```

`@nixpkgs//zlib` is the `cc_library`.

## Repository names

`repo_name` names the repository of a package for `use_repo`. The hub
repository still aliases `targets`, which may then be empty. Like the name of a
flake, `repo_name` must be unique across the modules that use the extension.

```starlark
nix_packages.package(
    name = "zlib",
    build_file_content = ...,  # same as above
    flake = "nixpkgs",
    outputs = [
        "out",
        "dev",
    ],
    repo_name = "zlib",
)
use_repo(nix_packages, "zlib")
```

`@zlib` is the `cc_library`.

## Lockfile

The extension evaluates the flake ahead of time and saves the store path of each
package for each system in `MODULE.bazel.lock`. Builds on other machines fetch
the saved store paths without evaluating the flake. If the store paths are
missing, e.g. without a lockfile, or stale after a change to the flake
directory, the extension evaluates the flake again. With
`--lockfile_mode=update`, the default, Bazel saves the new store paths in the
lockfile. With `--lockfile_mode=error`, e.g. in CI, Bazel fails instead.

A repository builds its package from the flake if the store paths are stale or
can't be fetched from a binary cache.

## Requirements

- `nix` must be on the `PATH`, with the `nix-command` and `flakes` features.
- Remote execution requires the store paths on the executors. Nix executables
  load other store paths, e.g. glibc. These store paths aren't inputs of the
  actions.

## Environment variables

- With `--repo_env=SKYFLAKE_VERBOSE=1`, each repository prints whether it
  fetches or builds each output, e.g. the binary cache that Nix copies a store
  path from, or why the store path can't be fetched.
- With `--repo_env=SKYFLAKE_REQUIRE_CACHE_FETCH=1`, a repository fails
  instead of building an output from the flake, e.g. to require in CI that
  every output is fetched from a binary cache.

[`alias`]: https://bazel.build/reference/be/general#alias
[`example/nix_packages`]: ../../example/nix_packages
[`inject_repo`]: https://bazel.build/rules/lib/globals/module#inject_repo

<a id="nix_packages"></a>

## nix_packages

<pre>
nix_packages = use_extension("@skyflake//extensions:nix_packages.bzl", "nix_packages")
nix_packages.flake(<a href="#nix_packages.flake-name">name</a>, <a href="#nix_packages.flake-build_timeout">build_timeout</a>, <a href="#nix_packages.flake-fetch_timeout">fetch_timeout</a>, <a href="#nix_packages.flake-flake_file">flake_file</a>, <a href="#nix_packages.flake-nix_config">nix_config</a>)
nix_packages.package(<a href="#nix_packages.package-name">name</a>, <a href="#nix_packages.package-binaries">binaries</a>, <a href="#nix_packages.package-build_file_content">build_file_content</a>, <a href="#nix_packages.package-flake">flake</a>, <a href="#nix_packages.package-outputs">outputs</a>, <a href="#nix_packages.package-package">package</a>, <a href="#nix_packages.package-repo_name">repo_name</a>,
                     <a href="#nix_packages.package-targets">targets</a>)
</pre>

Fetches the packages of Nix flakes from their store paths, and builds a package from its flake if its store path is stale or can't be fetched


**TAG CLASSES**

<a id="nix_packages.flake"></a>

### flake

Declares a flake

**Attributes**

| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="nix_packages.flake-name"></a>name |  Name of the hub repository of the flake, which `package` tags of this module also use for the flake   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="nix_packages.flake-build_timeout"></a>build_timeout |  Timeout in seconds to build an output from the flake   | Integer | optional |  `1800`  |
| <a id="nix_packages.flake-fetch_timeout"></a>fetch_timeout |  Timeout in seconds to fetch an output from a binary cache   | Integer | optional |  `600`  |
| <a id="nix_packages.flake-flake_file"></a>flake_file |  `flake.nix` of the flake. Every file in its directory is part of the flake.   | <a href="https://bazel.build/concepts/labels">Label</a> | required |  |
| <a id="nix_packages.flake-nix_config"></a>nix_config |  Nix settings for fetching and building the packages, e.g. `{"extra-substituters": "<url>"}`   | <a href="https://bazel.build/rules/lib/dict">Dictionary: String -> String</a> | optional |  `{}`  |

<a id="nix_packages.package"></a>

### package

Declares a package of a flake, whose targets are in the hub repository of the flake, e.g. `@<flake>//<name>`

**Attributes**

| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="nix_packages.package-name"></a>name |  Name of the package in the hub repository   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="nix_packages.package-binaries"></a>binaries |  Executables in `bin/` of the `out` output. Each one is a `native_binary` target with the name of the executable.   | List of strings | optional |  `[]`  |
| <a id="nix_packages.package-build_file_content"></a>build_file_content |  Content of the `BUILD.bazel` file of the repository, instead of the `binaries` targets   | String | optional |  `""`  |
| <a id="nix_packages.package-flake"></a>flake |  Name of a `flake` tag of this module   | String | required |  |
| <a id="nix_packages.package-outputs"></a>outputs |  Outputs of the package, e.g. `dev` for the headers of a library. The contents of `out` are at the root of the repository, and every other output is a directory named after it, e.g. `lib/libz.so` of `out` and `dev/include/zlib.h` of `dev`.   | List of strings | optional |  `["out"]`  |
| <a id="nix_packages.package-package"></a>package |  Name of the package in the `packages` output of the flake. Defaults to `name`.   | String | optional |  `""`  |
| <a id="nix_packages.package-repo_name"></a>repo_name |  Name of the repository of the package, for `use_repo`. Defaults to `<flake>__<name>`. The hub repository still aliases `targets`, which may then be empty with `build_file_content`.   | String | optional |  `""`  |
| <a id="nix_packages.package-targets"></a>targets |  Targets of `build_file_content` that the hub repository aliases. Required with `build_file_content`, unless `repo_name` is set.   | List of strings | optional |  `[]`  |


