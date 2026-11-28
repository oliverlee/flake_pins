"""Macro that generates, checks, and updates the pins of a flake."""

load("@rules_shell//shell:sh_binary.bzl", "sh_binary")
load("@rules_shell//shell:sh_test.bzl", "sh_test")
load("//private:flake_dir.bzl", "flake_dir")

_COPY = """
mkdir -p "$$dir/{dirname}"
cp -L $(execpath {src}) "$$dir/{src}"
"""

# Evaluating the flake fetches its inputs, e.g. nixpkgs, into the Nix store. The
# macOS sandbox doesn't allow writing the store, e.g. its `/nix/var/nix/db` lock
# with a single-user install, which writes the store without a daemon.
# `requires-network` allows only network access. Tags can't be selected per
# platform, so the genrule runs outside the sandbox on every platform.
#
# The files are copied because a `path:` flake can't use the symlinks Bazel
# creates for inputs.
_GENERATE = """
dir="$$(realpath "$$(mktemp -d)")"
{copies}
XDG_CACHE_HOME="$$(mktemp -d)" \\
nix --extra-experimental-features 'nix-command flakes' \\
  eval --impure --json --pretty --expr "
    (import \\"$$PWD/$(execpath {pins_nix})\\").generate \\"$$dir/{dir}\\"" \\
  > $@
"""

def flake_pins(
        *,
        name,
        flake,
        flake_lock,
        pins = "pins.json",
        tags = [],
        visibility = None):
    """Generates, checks, and updates the pins of a flake.

    The macro defines:

    - `<name>.generated`, which evaluates the flake and generates its pins;
    - `<name>_test`, which fails if `pins` differs from the generated pins;
    - `<name>.update`, which `bazel run` replaces `pins` with.

    Generating the pins evaluates the flake for every system it lists, which
    requires `nix` on the `PATH` of actions, e.g. `--action_env=PATH`, and
    fetches the inputs of the flake, e.g. nixpkgs.

    Args:
      name: Prefix of the target names.
      flake: `flake.nix` of the flake in this package. Every file in its
        directory is part of the flake.
      flake_lock: `flake.lock` of the flake, next to `flake`.
      pins: Pins file, which should be outside the directory of `flake`.
      tags: Tags of the targets, e.g. `manual`. `<name>.generated` is always
        `manual`.
      visibility: Visibility of `<name>_test` and `<name>.update`.
    """
    flake = native.package_relative_label(flake)
    if (flake.repo_name != native.repo_name() or
        flake.package != native.package_name()):
        fail("{} is not in this package".format(flake))
    dir = flake_dir(
        flake = flake,
        flake_lock = native.package_relative_label(flake_lock),
    )

    # A BUILD file in the directory would make a subpackage, whose files the
    # glob leaves out.
    srcs = native.glob(["/".join([p for p in [dir, "**"] if p])])
    generated = name + ".generated"
    pins_path = "/".join([p for p in [native.package_name(), pins] if p])

    native.genrule(
        name = generated,
        srcs = srcs,
        outs = [generated + ".json"],
        cmd = _GENERATE.format(
            copies = "".join([
                _COPY.format(
                    dirname = src.rpartition("/")[0],
                    src = src,
                )
                for src in srcs
            ]),
            dir = dir,
            pins_nix = Label("//private:pins.nix"),
        ),
        tags = tags + [
            tag
            for tag in ["manual", "no-remote-exec", "no-sandbox"]
            if tag not in tags
        ],
        tools = [Label("//private:pins.nix")],
        visibility = ["//visibility:private"],
    )

    sh_test(
        name = name + "_test",
        srcs = [Label("//private:pins_test.bash")],
        data = [pins, generated],
        env = {
            "GENERATED": "$(rootpath {})".format(generated),
            "PINS": "$(rootpath {})".format(pins),
            "UPDATE": "//{}:{}.update".format(native.package_name(), name),
        },
        tags = tags,
        visibility = visibility,
    )

    sh_binary(
        name = name + ".update",
        srcs = [Label("//private:update.bash")],
        data = [generated],
        env = {
            "GENERATED": "$(rootpath {})".format(generated),
            "PINS": pins_path,
        },
        tags = tags,
        visibility = visibility,
    )
