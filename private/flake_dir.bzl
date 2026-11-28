"""Checks the layout of a flake."""

visibility("//...")

def flake_dir(*, flake_file):
    """Returns the directory of a flake, relative to its package.

    Args:
      flake_file: Label of `flake.nix`.

    Returns:
      The directory of `flake_file`, relative to its package, or `""` for the
      package directory.
    """
    dir, _, basename = flake_file.name.rpartition("/")
    if basename != "flake.nix":
        fail("{} is not a flake.nix".format(flake_file))

    return dir
