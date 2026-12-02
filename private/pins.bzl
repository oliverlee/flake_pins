"""Helpers that evaluate and record the pins of flakes in module extensions."""

load(":nix.bzl", "nix")

visibility("//...")

_PINS_NIX = Label("//private:pins.nix")

# Evaluating the pins evaluates the flake for every system it lists. This
# fetches the inputs of the flake, e.g. nixpkgs.
_EVAL_TIMEOUT_SECONDS = 30 * 60

_EVAL_EXPR = """
(import {pins_nix}).{function} {dir}
"""

def _eval(mctx, function, dir):
    """Evaluates a function of `pins.nix` for a flake directory.

    Args:
      mctx: The module context.
      function: `scan` or `pins`.
      dir: Directory of the flake, a path without symlinks.

    Returns:
      The decoded JSON value of the function.
    """
    result = nix(
        mctx,
        [
            "eval",
            "--impure",
            "--json",
            "--expr",
            _EVAL_EXPR.format(
                dir = json.encode(str(dir)),
                function = function,
                pins_nix = json.encode(str(mctx.path(_PINS_NIX))),
            ),
        ],
        timeout = _EVAL_TIMEOUT_SECONDS,
    )
    if result.return_code != 0:
        fail("failed to evaluate {} of {}:\n{}".format(
            function,
            dir,
            result.stderr,
        ))
    return json.decode(result.stdout)

def flake_pins_of(mctx, *, flake_file, facts):
    """Returns the pins of a flake from the facts, or generates them.

    Args:
      mctx: The module context.
      flake_file: Label of `flake.nix`.
      facts: Facts of a previous evaluation of the extension.

    Returns:
      A tuple of the NAR hash of the flake and its pins.
    """

    # a `path:` flake can't use a path with a symlink in it, e.g. a module
    # added with `local_path_override`
    dir = mctx.path(flake_file).realpath.dirname

    scan = _eval(mctx, "scan", dir)

    # watch files in the main module (falsey `repo_name`)
    if not flake_file.repo_name:
        for scanned_dir in scan["dirs"]:
            mctx.path(scanned_dir).readdir(watch = "yes")
        for file in scan["files"]:
            mctx.watch(file)

    hash = scan["hash"]
    pins = facts[hash] if hash in facts else _eval(mctx, "pins", dir)
    return hash, pins

def extension_metadata(mctx, *, facts, recorded):
    """Returns the metadata of an extension that records pins.

    Args:
      mctx: The module context.
      facts: `mctx.facts`, or `None` before Bazel 8.5.
      recorded: Pins of each flake, by NAR hash.

    Returns:
      The result of `mctx.extension_metadata`.
    """

    # Bazel 8.5 records facts in `MODULE.bazel.lock`. Earlier versions record
    # pins in the extension-generated repositories by marking the extension as
    # *not* reproducible.
    if facts == None:
        return mctx.extension_metadata(reproducible = False)

    return mctx.extension_metadata(reproducible = True, facts = recorded)
