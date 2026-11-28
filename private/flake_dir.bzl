"""Checks the layout of a flake."""

visibility("//...")

def flake_dir(*, flake, flake_lock):
    """Returns the directory of a flake, relative to its package.

    Args:
      flake: Label of `flake.nix`.
      flake_lock: Label of `flake.lock`, which must be next to `flake`.

    Returns:
      The directory of `flake`, relative to its package, or `""` for the
      package directory.
    """
    dir, _, basename = flake.name.rpartition("/")
    if basename != "flake.nix":
        fail("{} is not a flake.nix".format(flake))

    # Nix reads the flake.lock next to flake.nix.
    lock = "/".join([p for p in [dir, "flake.lock"] if p])
    if flake_lock != flake.same_package_label(lock):
        fail("{} is not the flake.lock next to {}".format(flake_lock, flake))

    return dir
