"""Macro that generates, checks, and updates the pins of a flake."""

load("@rules_shell//shell:sh_binary.bzl", "sh_binary")
load("@rules_shell//shell:sh_test.bzl", "sh_test")

_COPY = """
mkdir -p "$$dir/{dirname}"
cp -L $(execpath {src}) "$$dir/{path}"
"""

# Evaluating the flake fetches its inputs, e.g. nixpkgs. The files are copied
# because a `path:` flake can't use the symlinks the sandbox creates for inputs.
_GENERATE = """
dir="$$(realpath "$$(mktemp -d)")"
{copies}
XDG_CACHE_HOME="$$(mktemp -d)" \\
nix --extra-experimental-features 'nix-command flakes' \\
  eval --impure --json --pretty --expr "
    (import $$PWD/$(execpath {pins_nix})).generate {{
      dir = \\"$$dir\\";
      files = [ {files} ];
    }}" \\
  > $@
"""

def flake_pins(*, name, flake, flake_lock, data = [], pins = "pins.json", tags = []):
    """Generates, checks, and updates the pins of a flake.

    The macro defines:

    - `<name>.generated`, which evaluates the flake and generates its pins;
    - `<name>_test`, which fails if `pins` differs from the generated pins;
    - `<name>.update`, which `bazel run` replaces `pins` with.

    Generating the pins evaluates the flake for every system it lists, which
    requires `nix` on the `PATH` of actions, e.g. `--action_env=PATH`. Every
    target is `manual`.

    Args:
      name: Prefix of the target names.
      flake: `flake.nix` of the flake, the `flake` of the `flake` tag.
      flake_lock: `flake.lock` of the flake, next to `flake`.
      data: Other files in the package of `flake` that evaluating the flake
        reads, e.g. the files of a `path:` input. Pass the same files as the
        `data` of the `flake` tag.
      pins: Pins file, the `pins` of the `flake` tag.
      tags: Tags of the targets, in addition to `manual`.
    """
    flake = native.package_relative_label(flake)
    flake_lock = native.package_relative_label(flake_lock)
    data = [native.package_relative_label(src) for src in data]
    if flake.name != "flake.nix":
        fail("{} is not a flake.nix".format(flake))

    # Nix reads the flake.lock next to flake.nix.
    if flake_lock != flake.same_package_label("flake.lock"):
        fail("{} is not the flake.lock next to {}".format(flake_lock, flake))
    for src in data:
        if src.repo_name != flake.repo_name or src.package != flake.package:
            fail("{} is not in the package of {}".format(src, flake))

    srcs = [flake_lock, flake] + data
    generated = name + ".generated"
    pins_path = "/".join([p for p in [native.package_name(), pins] if p])

    native.genrule(
        name = generated,
        srcs = [str(src) for src in srcs],
        outs = [generated + ".json"],
        cmd = _GENERATE.format(
            copies = "".join([
                _COPY.format(
                    dirname = src.name.rpartition("/")[0],
                    path = src.name,
                    src = src,
                )
                for src in srcs
            ]),
            files = " ".join(['\\"{}\\"'.format(src.name) for src in srcs]),
            pins_nix = Label("//private:pins.nix"),
        ),
        tags = tags + [
            "manual",
            "no-remote-exec",
            "requires-network",
        ],
        tools = [Label("//private:pins.nix")],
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
        tags = tags + ["manual"],
    )

    sh_binary(
        name = name + ".update",
        srcs = [Label("//private:update.bash")],
        data = [generated],
        env = {
            "GENERATED": "$(rootpath {})".format(generated),
            "PINS": pins_path,
        },
        tags = tags + ["manual"],
    )
