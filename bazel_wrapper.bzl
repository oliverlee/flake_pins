"""Macro that keeps `tools/bazel` up to date with the pins of a flake."""

load("@rules_shell//shell:sh_binary.bzl", "sh_binary")
load("@rules_shell//shell:sh_test.bzl", "sh_test")
load("//private:action_env.bzl", "action_env", "exec_files")

_GENERATED = Label("@flake_pins_bazel_wrapper//:bazel")
_ENV_BASH = Label("@flake_pins_bazel_wrapper//:env.bash")

def bazel_wrapper(*, name = "bazel_wrapper", **kwargs):
    """Declares targets that update and check `tools/bazel`.

    `tools/bazel` runs Bazel with the packages of the `flake` tag of the
    `bazel_wrapper` extension in the root module. Bazelisk runs `tools/bazel`.
    The macro must be in `tools/BUILD.bazel`.

    Declares two targets:

    - `<name>.update`: `bazelisk run //tools:<name>.update` writes
      `tools/bazel`.
    - `<name>.test`: fails if `tools/bazel` differs from the script generated
      from the store paths recorded in `MODULE.bazel.lock`, or if Bazel
      doesn't use the options in `.flake_pins/bazelrc`.

    Args:
      name: Prefix of the names of the targets.
      **kwargs: Common attributes of `<name>.update` and `<name>.test`, e.g.
        `tags`.
    """
    if native.package_name() != "tools":
        fail("`bazel_wrapper` must be in the `tools` package: bazelisk runs `tools/bazel`")

    sh_binary(
        name = name + ".update",
        srcs = [Label("//private:update_file.bash")],
        args = [
            "$(rootpath {})".format(_GENERATED),
            "tools/bazel",
            "executable",
        ],
        data = [_GENERATED],
        **kwargs
    )

    action_env(
        name = name + ".action_env",
        tags = ["manual"],
        visibility = ["//visibility:private"],
    )

    exec_files(
        name = name + ".exec_action_env",
        src = name + ".action_env",
        tags = ["manual"],
        visibility = ["//visibility:private"],
    )

    sh_test(
        name = name + ".test",
        srcs = [Label("//private:bazel_wrapper_test.bash")],
        data = [
            "bazel",
            name + ".exec_action_env",
            _ENV_BASH,
            _GENERATED,
        ],
        env = {
            "ENV_BASH": "$(rootpath {})".format(_ENV_BASH),
            "EXEC_ACTION_ENV": "$(rootpath {}.exec_action_env)".format(name),
            "GENERATED": "$(rootpath {})".format(_GENERATED),
            "WRAPPER": "$(rootpath bazel)",
        },
        **kwargs
    )
