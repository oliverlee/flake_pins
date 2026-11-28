"""Module extension that fetches Nix flake packages from pinned store paths."""

load("//private:flake_package.bzl", "flake_package")
load("//private:hub.bzl", "hub")
load("//private:nix.bzl", "last_line", "nix")

_PINS_NIX = Label("//private:pins.nix")

# Evaluates to the pinned store path of each package for this system. Fails if
# the pins are stale.
_PINNED_PATHS_EXPR = """
(import {pins_nix}).paths {{
  pinsFile = "{pins}";
  dir = "{dir}";
  files = [ {files} ];
}}
"""

_NATIVE_BINARY = """
native_binary(
    name = "{binary}",
    src = "bin/{binary}",
    out = "{binary}",
    visibility = ["//visibility:public"],
)
"""

_flake = tag_class(
    attrs = {
        "name": attr.string(
            mandatory = True,
            doc = "Name of the hub repository of the flake, which `package` " +
                  "tags of this module also use for the flake",
        ),
        "data": attr.label_list(
            doc = "Other files in the package of `flake` that evaluating the " +
                  "flake reads, e.g. the files of a `path:` input",
        ),
        "flake": attr.label(
            mandatory = True,
            doc = "`flake.nix` of the flake",
        ),
        "flake_lock": attr.label(
            mandatory = True,
            doc = "`flake.lock` of the flake, next to `flake`",
        ),
        "nix_options": attr.string_list(
            doc = "Options to `nix build` for fetching and building the " +
                  "packages, e.g. `--option extra-substituters <url>`",
        ),
        "pins": attr.label(
            doc = "Pins that the `flake_pins` macro generates. Without pins, " +
                  "every package is built from the flake.",
        ),
    },
    doc = "Declares a flake",
)

_package = tag_class(
    attrs = {
        "name": attr.string(
            mandatory = True,
            doc = "Name of the package in the hub repository",
        ),
        "binaries": attr.string_list(
            doc = "Executables in `bin/` of the package. Each one is a " +
                  "`native_binary` target with the name of the executable.",
        ),
        "build_file_content": attr.string(
            doc = "Content of the `BUILD.bazel` file of the repository, " +
                  "instead of the `binaries` targets",
        ),
        "build_timeout": attr.int(
            default = 30 * 60,
            doc = "Seconds that building the package from the flake may take",
        ),
        "fetch_timeout": attr.int(
            default = 10 * 60,
            doc = "Seconds that fetching the pinned store path may take",
        ),
        "flake": attr.string(
            mandatory = True,
            doc = "Name of a `flake` tag of this module",
        ),
        "outputs": attr.string_list(
            default = ["out"],
            doc = "Outputs of the package, e.g. `dev` for the headers of a " +
                  "library. With one output, its contents are at the root " +
                  "of the repository; with several, each output is a " +
                  "directory named after it.",
        ),
        "package": attr.string(
            doc = "Name of the package in the `packages` output of the " +
                  "flake. Defaults to `name`.",
        ),
        "targets": attr.string_list(
            doc = "Targets of `build_file_content` that the hub repository " +
                  "aliases. Defaults to `binaries`, or to `name` with " +
                  "`build_file_content`.",
        ),
    },
    doc = (
        "Declares a package of a flake, whose targets are in the hub " +
        "repository of the flake, e.g. `@<flake>//<name>`"
    ),
)

def _files(flake):
    return ["flake.lock", "flake.nix"] + [src.name for src in flake.data]

def _store_paths(mctx, flake):
    """Returns the pinned store path of each output of each package of a flake.

    Args:
      mctx: The module context.
      flake: A `flake` tag.

    Returns:
      A dict from package name to a dict from output to store path, empty if
      the pins are missing or stale.
    """
    if not flake.pins:
        return {}

    labels = [flake.flake, flake.flake_lock, flake.pins, _PINS_NIX] + flake.data
    for label in labels:
        mctx.watch(label)

    result = nix(mctx, [
        "eval",
        "--impure",
        "--json",
        "--expr",
        _PINNED_PATHS_EXPR.format(
            dir = mctx.path(flake.flake).dirname,
            files = " ".join([json.encode(f) for f in _files(flake)]),
            pins = mctx.path(flake.pins),
            pins_nix = mctx.path(_PINS_NIX),
        ),
    ])
    if result.return_code != 0:
        # buildifier: disable=print
        print("building the packages of {} from the flake: {}".format(
            flake.flake,
            last_line(result.stderr),
        ))
        return {}

    return json.decode(result.stdout)

def _build_file_content(package):
    if package.build_file_content:
        return package.build_file_content
    if not package.binaries:
        fail("package {} sets neither binaries nor build_file_content".format(
            package.name,
        ))

    return "\n".join(
        ['load("@bazel_skylib//rules:native_binary.bzl", "native_binary")'] +
        [_NATIVE_BINARY.format(binary = b) for b in package.binaries],
    )

def _targets(package):
    if package.targets:
        return package.targets
    if package.build_file_content:
        return [package.name]
    return package.binaries

def _flake_pins_impl(mctx):
    hubs = {}
    for module in mctx.modules:
        flakes = {}
        for flake in module.tags.flake:
            if flake.name in hubs:
                fail("modules {} and {} both declare flake {}".format(
                    hubs[flake.name],
                    module.name,
                    flake.name,
                ))
            hubs[flake.name] = module.name
            if flake.flake.name != "flake.nix":
                fail("{} is not a flake.nix".format(flake.flake))

            # Nix reads the flake.lock next to flake.nix.
            if flake.flake_lock != flake.flake.same_package_label("flake.lock"):
                fail("{} is not the flake.lock next to {}".format(
                    flake.flake_lock,
                    flake.flake,
                ))
            for src in flake.data:
                if (src.repo_name != flake.flake.repo_name or
                    src.package != flake.flake.package):
                    fail("{} is not in the package of {}".format(
                        src,
                        flake.flake,
                    ))
            flakes[flake.name] = struct(
                tag = flake,
                store_paths = _store_paths(mctx, flake),
                repos = {},
                targets = {},
            )

        for package in module.tags.package:
            if package.flake not in flakes:
                fail("module {} declares no flake {}".format(
                    module.name,
                    package.flake,
                ))
            flake = flakes[package.flake]
            if package.name in flake.repos:
                fail("flake {} declares package {} twice".format(
                    package.flake,
                    package.name,
                ))

            repo = "{}__{}".format(package.flake, package.name)
            flake.repos[package.name] = repo
            flake.targets[package.name] = _targets(package)

            flake_package_name = package.package or package.name
            pinned = flake.store_paths.get(flake_package_name, {})
            flake_package(
                name = repo,
                build_file_content = _build_file_content(package),
                build_timeout = package.build_timeout,
                data = flake.tag.data,
                fetch_timeout = package.fetch_timeout,
                flake = flake.tag.flake,
                flake_lock = flake.tag.flake_lock,
                nix_options = flake.tag.nix_options,
                outputs = package.outputs,
                package = flake_package_name,
                store_paths = {
                    output: pinned[output]
                    for output in package.outputs
                    if output in pinned
                },
            )

        for name, flake in flakes.items():
            hub(
                name = name,
                repos = flake.repos,
                targets = flake.targets,
            )

    return mctx.extension_metadata(reproducible = True)

flake_pins = module_extension(
    implementation = _flake_pins_impl,
    tag_classes = {
        "flake": _flake,
        "package": _package,
    },
    doc = (
        "Fetches the packages of Nix flakes from their pinned store paths, " +
        "and builds a package from its flake if its pin is stale or can't " +
        "be fetched"
    ),
)
