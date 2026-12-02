"""Repository rule that fetches or builds the outputs of a package of a flake."""

load(":nix.bzl", "last_line", "nix", "nix_config_options")

visibility("//...")

# Building a package that isn't cached can take longer than the 10 minute
# default timeout of `repository_ctx.execute`.
_BUILD_TIMEOUT_SECONDS = 30 * 60

_PINS_NIX = Label("//private:pins.nix")

# `--repo_env=FLAKE_PINS_VERBOSE=1` prints whether each output is fetched or
# built, e.g. the binary cache that Nix copies a store path from.
_VERBOSE = "FLAKE_PINS_VERBOSE"

# `--repo_env=FLAKE_PINS_REQUIRE_CACHE_FETCH=1` fails instead of building an
# output from the flake, e.g. to require in CI that every output is fetched.
_REQUIRE_CACHE_FETCH = "FLAKE_PINS_REQUIRE_CACHE_FETCH"

# `nix build --out-link <prefix>` links `out` at `<prefix>` and every other
# output at `<prefix>-<output>`.
_OUT_LINK_PREFIX = "flake_pins/out-link"

# Evaluates to the pinned store path of each output of the package for this
# system. Fails if the pins are stale.
_PINNED_PATHS_EXPR = """
(import {pins_nix}).paths {{
  pinsFile = {pins};
  dir = {dir};
  package = {package};
}}
"""

def _pinned_paths(rctx, flake_dir):
    """Returns the pinned store path of each output of the package.

    Args:
      rctx: The repository context.
      flake_dir: Directory of the flake, a path without symlinks.

    Returns:
      A struct with a dict from output to pinned `store_paths`, and the
      `reason` it's empty, or `None`.
    """
    pins = rctx.path("flake_pins/pins.json")
    rctx.file(pins, rctx.attr.pins, executable = False)
    rctx.watch(_PINS_NIX)
    result = nix(rctx, [
        "eval",
        "--impure",
        "--json",
        "--expr",
        _PINNED_PATHS_EXPR.format(
            dir = json.encode(str(flake_dir)),
            package = json.encode(rctx.attr.package),
            pins = json.encode(str(pins)),
            pins_nix = json.encode(str(rctx.path(_PINS_NIX))),
        ),
    ])
    if result.return_code != 0:
        return struct(store_paths = {}, reason = last_line(result.stderr))
    return struct(store_paths = json.decode(result.stdout), reason = None)

def _fetch(rctx, *, store_path, out_link, verbose):
    """Fetches a store path from a binary cache.

    Args:
      rctx: The repository context.
      store_path: The pinned store path.
      out_link: Path of the out link to create in the repository.
      verbose: Whether to print the output of `nix build`.

    Returns:
      The reason the fetch failed, or `None`.
    """
    fetched = nix(
        rctx,
        ["build", "--out-link", out_link, store_path] + nix_config_options(rctx.attr.nix_config),
    )
    if fetched.return_code != 0:
        return last_line(fetched.stderr)
    if verbose:
        # buildifier: disable=print
        print("fetched {}:\n{}".format(store_path, fetched.stderr))
    return None

def _build(rctx, *, flake_dir, installable, reason, verbose):
    """Builds an output of the package from the flake.

    Args:
      rctx: The repository context.
      flake_dir: Directory of the flake, a path without symlinks.
      installable: The output in the flake, e.g. `zlib^dev`.
      reason: Why the pinned store path wasn't fetched.
      verbose: Whether to print the reason and the output of `nix build`.
    """
    built = nix(
        rctx,
        [
            "build",
            "--out-link",
            _OUT_LINK_PREFIX,
            "path:{}#{}".format(flake_dir, installable),
        ] + nix_config_options(rctx.attr.nix_config),
        timeout = _BUILD_TIMEOUT_SECONDS,
    )
    if built.return_code != 0:
        fail("failed to build {}:\n{}".format(installable, built.stderr))
    if verbose:
        # buildifier: disable=print
        print("built {} from the flake: {}\n{}".format(
            installable,
            reason,
            built.stderr,
        ))

def _flake_package_impl(rctx):
    # A `path:` flake can't use a path with a symlink in it, e.g. a module
    # added with `local_path_override`.
    flake_dir = rctx.path(rctx.attr.flake_file).realpath.dirname

    # The hash of the flake directory covers every file in it.
    rctx.watch_tree(flake_dir)

    verbose = bool(rctx.getenv(_VERBOSE))
    pinned = _pinned_paths(rctx, flake_dir)
    for output in rctx.attr.outputs:
        installable = "{}^{}".format(rctx.attr.package, output)

        # The out link keeps Nix from garbage collecting the store path until
        # the repository is deleted.
        out_link = _OUT_LINK_PREFIX
        if output != "out":
            out_link += "-" + output

        if pinned.reason:
            reason = pinned.reason
        elif output in pinned.store_paths:
            reason = _fetch(
                rctx,
                store_path = pinned.store_paths[output],
                out_link = out_link,
                verbose = verbose,
            )
        else:
            fail("package {} has no output {}, only {}".format(
                rctx.attr.package,
                output,
                ", ".join(sorted(pinned.store_paths)),
            ))

        if reason:
            if rctx.getenv(_REQUIRE_CACHE_FETCH):
                fail("unable to find a pinned store path of {} in a binary cache: {}".format(
                    installable,
                    reason,
                ))
            _build(
                rctx,
                flake_dir = flake_dir,
                installable = installable,
                reason = reason,
                verbose = verbose,
            )

        store_path = rctx.path(out_link).realpath

        # Like `nix build`, which links `out` as `result` and other outputs
        # as `result-<output>`.
        if output == "out":
            for child in store_path.readdir():
                rctx.symlink(child, child.basename)
        else:
            rctx.symlink(store_path, output)

    rctx.file("BUILD.bazel", rctx.attr.build_file_content, executable = False)

flake_package = repository_rule(
    implementation = _flake_package_impl,
    attrs = {
        "build_file_content": attr.string(mandatory = True),
        "flake_file": attr.label(
            mandatory = True,
            doc = "`flake.nix` of the flake",
        ),
        "nix_config": attr.string_dict(
            doc = "Nix settings for `nix build`",
        ),
        "outputs": attr.string_list(
            mandatory = True,
            doc = "Outputs of the package. The contents of `out` are at " +
                  "the root of the repository, and every other output is a " +
                  "directory named after it.",
        ),
        "package": attr.string(
            mandatory = True,
            doc = "Name of the package in the `packages` output of the flake",
        ),
        "pins": attr.string(
            mandatory = True,
            doc = "JSON of the NAR hash of the flake directory and the store " +
                  "paths of the package for each system",
        ),
    },
    doc = (
        "Symlinks the outputs of a flake package, fetching their pinned " +
        "store paths from a binary cache or building them from the flake"
    ),
)
