"""Repository rule that fetches or builds a package of a flake."""

load(":nix.bzl", "last_line", "nix")

visibility("//...")

def _copy_flake(rctx, dest):
    """Copies the files of the flake into `dest`.

    A `path:` flake can't use a path with a symlink in it, e.g. a module added
    with `local_path_override`. Each file keeps its path relative to the
    package of `flake`.

    Args:
      rctx: The repository context.
      dest: Directory in the repository to copy the files into.

    Returns:
      The directory of the copied flake.
    """
    flake = rctx.attr.flake
    for src in [flake, rctx.attr.flake_lock] + rctx.attr.data:
        rctx.file(
            "{}/{}".format(dest, src.name),
            rctx.read(src),
            executable = False,
        )

    return rctx.path("{}/flake.nix".format(dest)).realpath.dirname

def _realise(rctx, output, out_link):
    """Fetches the pinned store path of an output, or builds the output.

    Args:
      rctx: The repository context.
      output: Name of the output of the package, e.g. `out` or `dev`.
      out_link: Path of the out link to create in the repository.

    Returns:
      The store path of the output.
    """
    installable = "{}^{}".format(rctx.attr.package, output)
    store_path = rctx.attr.store_paths.get(output)
    if store_path:
        fetched = nix(
            rctx,
            ["build", "--out-link", out_link, store_path] +
            rctx.attr.nix_options,
            timeout = rctx.attr.fetch_timeout,
        )
        if fetched.return_code == 0:
            return rctx.path(out_link).realpath
        reason = last_line(fetched.stderr)
    else:
        reason = "no pinned store path"

    if rctx.getenv("FLAKE_PINS_REQUIRE_PINS") == "1":
        fail("not building {} from the flake: {}".format(installable, reason))

    # buildifier: disable=print
    print("building {} from the flake: {}".format(installable, reason))

    flake_dir = _copy_flake(rctx, "flake_pins/flake")
    built = nix(
        rctx,
        [
            "build",
            "--out-link",
            out_link,
            "path:{}#{}".format(flake_dir, installable),
        ] + rctx.attr.nix_options,
        timeout = rctx.attr.build_timeout,
    )
    if built.return_code != 0:
        fail("failed to build {}:\n{}".format(installable, built.stderr))

    return rctx.path(out_link).realpath

def _flake_package_impl(rctx):
    outputs = rctx.attr.outputs
    for output in outputs:
        # The out link keeps Nix from garbage collecting the store path until
        # the repository is deleted.
        store_path = _realise(rctx, output, "flake_pins/out-link-" + output)

        if len(outputs) > 1:
            rctx.symlink(store_path, output)
        else:
            for child in store_path.readdir():
                rctx.symlink(child, child.basename)

    rctx.file("BUILD.bazel", rctx.attr.build_file_content, executable = False)

flake_package = repository_rule(
    implementation = _flake_package_impl,
    attrs = {
        "build_file_content": attr.string(mandatory = True),
        "build_timeout": attr.int(
            mandatory = True,
            doc = "Seconds that building the package from the flake may take",
        ),
        "data": attr.label_list(
            doc = "Other files in the package of `flake` that evaluating " +
                  "the flake reads",
        ),
        "fetch_timeout": attr.int(
            mandatory = True,
            doc = "Seconds that fetching the pinned store path may take",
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
            doc = "Options to `nix build`, e.g. `--option` settings",
        ),
        "outputs": attr.string_list(
            mandatory = True,
            doc = "Outputs of the package. With one output, its contents are " +
                  "at the root of the repository; with several, each output " +
                  "is a directory named after it.",
        ),
        "package": attr.string(
            mandatory = True,
            doc = "Name of the package in the `packages` output of the flake",
        ),
        "store_paths": attr.string_dict(
            doc = "Pinned store path of each output, fetched from a binary " +
                  "cache",
        ),
    },
    doc = (
        "Symlinks the outputs of a flake package, fetching their pinned " +
        "store paths from a binary cache or building them from the flake"
    ),
)
