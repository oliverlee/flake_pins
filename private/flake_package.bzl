"""Repository rule that fetches or builds a package of a flake."""

load(":nix.bzl", "last_line", "nix")

visibility("//...")

# Building a package that isn't cached can take longer than the 10 minute
# default timeout of `repository_ctx.execute`.
_BUILD_TIMEOUT_SECONDS = 30 * 60

_PINS_NIX = Label("//private:pins.nix")

# Evaluates to the pinned store path of the package for this system. Fails if
# the pins are stale.
_PINNED_PATH_EXPR = """
(import {pins_nix}).path {{
  pinsFile = {pins};
  dir = {dir};
  package = {package};
}}
"""

def _pinned_path(rctx, flake_dir):
    """Returns the pinned store path of the package.

    Args:
      rctx: The repository context.
      flake_dir: Directory of the flake, a path without symlinks.

    Returns:
      A struct with the pinned `store_path`, or `None` and the `reason` there
      is no pinned store path.
    """
    if not rctx.attr.pins:
        return struct(store_path = None, reason = "no pins")

    rctx.watch(rctx.attr.pins)
    rctx.watch(_PINS_NIX)
    result = nix(rctx, [
        "eval",
        "--impure",
        "--raw",
        "--expr",
        _PINNED_PATH_EXPR.format(
            dir = json.encode(str(flake_dir)),
            package = json.encode(rctx.attr.output),
            pins = json.encode(str(rctx.path(rctx.attr.pins))),
            pins_nix = json.encode(str(rctx.path(_PINS_NIX))),
        ),
    ])
    if result.return_code != 0:
        return struct(store_path = None, reason = last_line(result.stderr))
    return struct(store_path = result.stdout, reason = None)

def _realise(rctx, out_link):
    """Fetches the pinned store path of the package, or builds the package.

    Args:
      rctx: The repository context.
      out_link: Path of the out link to create in the repository.

    Returns:
      The store path of the `out` output of the package.
    """

    # A `path:` flake can't use a path with a symlink in it, e.g. a module
    # added with `local_path_override`.
    flake_dir = rctx.path(rctx.attr.flake).realpath.dirname

    # The hash of the flake directory covers every file in it.
    rctx.watch_tree(flake_dir)

    pinned = _pinned_path(rctx, flake_dir)
    if pinned.store_path:
        fetched = nix(
            rctx,
            ["build", "--out-link", out_link, pinned.store_path] +
            rctx.attr.nix_options,
        )
        if fetched.return_code == 0:
            return rctx.path(out_link).realpath
        reason = last_line(fetched.stderr)
    else:
        reason = pinned.reason

    # buildifier: disable=print
    print("building {} from the flake: {}".format(rctx.attr.output, reason))

    built = nix(
        rctx,
        [
            "build",
            "--out-link",
            out_link,
            "path:{}#{}".format(flake_dir, rctx.attr.output),
        ] + rctx.attr.nix_options,
        timeout = _BUILD_TIMEOUT_SECONDS,
    )
    if built.return_code != 0:
        fail("failed to build {}:\n{}".format(rctx.attr.output, built.stderr))

    return rctx.path(out_link).realpath

def _flake_package_impl(rctx):
    # The out link keeps Nix from garbage collecting the store path until the
    # repository is deleted.
    store_path = _realise(rctx, "flake_pins/out-link")

    for child in store_path.readdir():
        rctx.symlink(child, child.basename)

    rctx.file("BUILD.bazel", rctx.attr.build_file_content, executable = False)

flake_package = repository_rule(
    implementation = _flake_package_impl,
    attrs = {
        "build_file_content": attr.string(mandatory = True),
        "flake": attr.label(
            mandatory = True,
            doc = "`flake.nix` of the flake",
        ),
        "nix_options": attr.string_list(
            doc = "Options to `nix build`, e.g. `--option` settings",
        ),
        "output": attr.string(
            mandatory = True,
            doc = "Name of the package in the `packages` output of the flake",
        ),
        "pins": attr.label(
            doc = "Pins of the flake. Without pins, the package is built from " +
                  "the flake.",
        ),
    },
    doc = (
        "Symlinks the contents of a flake package, fetching its pinned store " +
        "path from a binary cache or building it from the flake"
    ),
)
