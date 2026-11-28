"""Module extension that fetches Nix flake packages from pinned store paths."""

load("//private:flake_dir.bzl", "flake_dir")
load("//private:flake_package.bzl", "flake_package")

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
            doc = "Name that `package` tags of this module use for the flake",
        ),
        "flake": attr.label(
            mandatory = True,
            doc = "`flake.nix` of the flake. Every file in its directory " +
                  "is part of the flake.",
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
            doc = "Pins that the `flake_pins` macro generates, which " +
                  "should be outside the directory of `flake`. Without " +
                  "pins, every package is built from the flake.",
        ),
    },
    doc = "Declares a flake",
)

_package = tag_class(
    attrs = {
        "name": attr.string(
            mandatory = True,
            doc = "Name of the repository",
        ),
        "binaries": attr.string_list(
            doc = "Executables in `bin/` of the `out` output. Each one is " +
                  "a `native_binary` target with the name of the " +
                  "executable.",
        ),
        "build_file_content": attr.string(
            doc = "Content of the `BUILD.bazel` file of the repository, " +
                  "instead of the `binaries` targets",
        ),
        "flake": attr.string(
            mandatory = True,
            doc = "Name of a `flake` tag of this module",
        ),
        "outputs": attr.string_list(
            default = ["out"],
            doc = "Outputs of the package, e.g. `dev` for the headers of a " +
                  "library. The contents of `out` are at the root of the " +
                  "repository, and every other output is a directory named " +
                  "after it, e.g. `lib/libz.so` of `out` and " +
                  "`dev/include/zlib.h` of `dev`.",
        ),
        "package": attr.string(
            doc = "Name of the package in the `packages` output of the " +
                  "flake. Defaults to `name`.",
        ),
    },
    doc = "Declares a repository with a package of a flake",
)

def _build_file_content(package):
    if package.build_file_content:
        return package.build_file_content
    if not package.binaries:
        fail("package {} sets neither binaries nor build_file_content".format(
            package.name,
        ))
    if "out" not in package.outputs:
        fail("package {} sets binaries without the out output".format(
            package.name,
        ))

    return "\n".join(
        ['load("@bazel_skylib//rules:native_binary.bzl", "native_binary")'] +
        [_NATIVE_BINARY.format(binary = b) for b in package.binaries],
    )

def _flake_pins_impl(mctx):
    repos = {}
    for module in mctx.modules:
        flakes = {}
        for flake in module.tags.flake:
            if flake.name in flakes:
                fail("module {} declares flake {} twice".format(
                    module.name,
                    flake.name,
                ))
            flake_dir(
                flake = flake.flake,
                flake_lock = flake.flake_lock,
            )
            flakes[flake.name] = flake

        for package in module.tags.package:
            if package.flake not in flakes:
                fail("module {} declares no flake {}".format(
                    module.name,
                    package.flake,
                ))
            if package.name in repos:
                fail("repository {} is declared twice".format(package.name))
            repos[package.name] = True

            flake = flakes[package.flake]
            flake_package(
                name = package.name,
                build_file_content = _build_file_content(package),
                flake = flake.flake,
                nix_options = flake.nix_options,
                outputs = package.outputs,
                package = package.package or package.name,
                pins = flake.pins,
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
