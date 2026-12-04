"""Module extension that generates `tools/bazel` and records the store paths of its flake."""

load("@bazel_skylib//lib:paths.bzl", "paths")
load("//private:bazel_wrapper_repo.bzl", "bazel_wrapper_repo")
load("//private:fetch_paths.bzl", "extension_metadata", "fetch_paths_of")
load("//private:flake_dir.bzl", "flake_dir")

_flake = tag_class(
    attrs = {
        "flake_file": attr.label(
            mandatory = True,
            doc = "`flake.nix` of the flake. Every file in its directory " +
                  "is part of the flake.",
        ),
        "ld_library_path": attr.bool(
            doc = "If true, `lib/` of `package` is the `LD_LIBRARY_PATH` " +
                  "of the actions and the repository rules of Bazel, e.g. " +
                  "for prebuilt binaries that load shared libraries",
        ),
        "nix_config": attr.string_dict(
            doc = "Nix settings for fetching and building the packages, " +
                  "e.g. `{\"extra-substituters\": \"<url>\"}`",
        ),
        "package": attr.string(
            default = "default",
            doc = "`bin/` of this package of the flake is the `PATH` of " +
                  "Bazel, its actions, and its repository rules, e.g. a " +
                  "`buildEnv` of the tools used by Bazel",
        ),
        "shell_executable": attr.string(
            doc = "`bin/bash` of this package of the flake is the " +
                  "`--shell_executable` of Bazel. Must provide the " +
                  "`bin/bash` of `package`.",
        ),
    },
    doc = "Declares the flake of `tools/bazel`. This can only be used " +
          "once by a dev dependency.",
)

# `@flake_pins//:bazel_wrapper.bzl` refers to this repository. The extension
# creates it even without a `flake` tag. Without facts, `tools/bazel` reads the
# store paths in `MODULE.bazel.lock` from the attributes of this repository.
_REPO = "flake_pins_bazel_wrapper"

def _repo_attrs(mctx, *, tag, facts):
    """Returns the attributes of `bazel_wrapper_repo` for a `flake` tag.

    Args:
      mctx: The module context.
      tag: The `flake` tag.
      facts: Facts of a previous evaluation of the extension.

    Returns:
      A tuple of the NAR hash of the flake, its fetch paths, and a dict of the
      attributes.
    """

    # `tools/bazel` is in the workspace of the root module. Bazel ignores the
    # dev dependencies of other modules.
    if not mctx.is_dev_dependency(tag):
        fail("use the bazel_wrapper extension with dev_dependency = True")

    dir = flake_dir(flake_file = tag.flake_file)
    hash, fetch_paths = fetch_paths_of(mctx, flake_file = tag.flake_file, facts = facts)

    # A package may be missing for some systems. `bazel_wrapper_repo` fails on
    # those systems only.
    for package in [tag.package, tag.shell_executable]:
        if package and not [
            packages
            for packages in fetch_paths["store_paths"].values()
            if "out" in packages.get(package, {})
        ]:
            fail("flake {} has no package {} with an out output".format(
                tag.flake_file,
                package,
            ))

    return hash, fetch_paths, {
        "fetch_paths": json.encode(fetch_paths),
        "flake_dir": paths.join(tag.flake_file.package, dir),
        "ld_library_path": tag.ld_library_path,
        "nix_config": tag.nix_config,
        "package": tag.package,
        "shell_package": tag.shell_executable,
    }

def _bazel_wrapper_impl(mctx):
    facts = getattr(mctx, "facts", None)
    recorded = {}

    attrs = None
    for module in mctx.modules:
        for tag in module.tags.flake:
            if attrs:
                fail("bazel_wrapper has more than one flake tag")
            hash, fetch_paths, attrs = _repo_attrs(
                mctx,
                tag = tag,
                facts = facts or {},
            )
            recorded[hash] = fetch_paths

    bazel_wrapper_repo(name = _REPO, **(attrs or {}))

    return extension_metadata(mctx, facts = facts, recorded = recorded)

bazel_wrapper = module_extension(
    implementation = _bazel_wrapper_impl,
    tag_classes = {
        "flake": _flake,
    },
    doc = (
        "Generates `tools/bazel` to run Bazel with the `PATH` and the " +
        "shell executable of the packages of a flake. See " +
        "`bazel_wrapper.bzl`."
    ),
)
