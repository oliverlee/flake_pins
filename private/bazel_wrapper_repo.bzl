"""Repository rule that generates `tools/bazel` from the pins of a flake."""

load("@bazel_skylib//lib:shell.bzl", "shell")
load(":nix.bzl", "nix_config_options")

visibility("//...")

# mappings to a Nix `system`
_NIX_ARCHES = {
    "aarch64": "aarch64",
    "amd64": "x86_64",
    "arm64": "aarch64",
    "x86_64": "x86_64",
}
_NIX_OSES = {
    "linux": "linux",
    "mac os x": "darwin",
}

def _nix_system(rctx):
    return "{}-{}".format(
        _NIX_ARCHES.get(rctx.os.arch, rctx.os.arch),
        _NIX_OSES.get(rctx.os.name, rctx.os.name),
    )

def _pinned_path_cases(*, pins, packages):
    """Returns the cases of `pinned_path` in the script.

    Args:
      pins: The pins of the flake.
      packages: Names of the packages to pin.

    Returns:
      One case per system and package with a pin. Each case prints the store
      path of `out`.

      For example:
        'aarch64-darwin default') echo '/nix/store/3phf581j9rqlkws87828g4xzji48ir3b-bazel-env' ;;
        'aarch64-darwin bash') echo '/nix/store/spz5lsild4lzvgzl83va7zx03kmwqkf4-bash-interactive-5.3p9' ;;
        ...
    """
    return "\n".join([
        "    {pattern}) echo {store_path} ;;".format(
            pattern = shell.quote(system + " " + package),
            store_path = shell.quote(system_packages[package]["out"]),
        )
        for system, system_packages in sorted(pins["paths"].items())
        for package in packages
        if package in system_packages
    ])

def _env_bash(rctx, pins):
    """Returns `env.bash` for `bazel_wrapper_test`.

    Args:
      rctx: The repository context.
      pins: The pins of the flake.

    Returns:
      The content of `env.bash`.
    """
    system = _nix_system(rctx)
    packages = pins["paths"].get(system, {})
    for package in [rctx.attr.package, rctx.attr.shell_package]:
        if package and "out" not in packages.get(package, {}):
            fail("the flake in {} has no package {} with an out output for {}".format(
                rctx.attr.flake_dir,
                package,
                system,
            ))

    expected_path = packages[rctx.attr.package]["out"] + "/bin"
    expected_shell = ""
    if rctx.attr.shell_package:
        expected_shell = packages[rctx.attr.shell_package]["out"] + "/bin/bash"
    expected_library_path = ""
    if rctx.attr.ld_library_path:
        expected_library_path = packages[rctx.attr.package]["out"] + "/lib"

    return """\
expected_path={expected_path}
expected_shell={expected_shell}
expected_library_path={expected_library_path}
repo_env_path={repo_env_path}
repo_env_library_path={repo_env_library_path}
""".format(
        expected_path = shell.quote(expected_path),
        expected_shell = shell.quote(expected_shell),
        expected_library_path = shell.quote(expected_library_path),
        repo_env_path = shell.quote(rctx.getenv("PATH") or ""),
        repo_env_library_path = shell.quote(rctx.getenv("LD_LIBRARY_PATH") or ""),
    )

def _bazel_wrapper_repo_impl(rctx):
    if not rctx.attr.package:
        fail("the root module has no `flake` tag of the `bazel_wrapper` extension")

    packages = [rctx.attr.package]
    if rctx.attr.shell_package:
        packages.append(rctx.attr.shell_package)

    pins = json.decode(rctx.attr.pins)
    rctx.template(
        "bazel",
        Label("//private:bazel_wrapper.bash.tpl"),
        substitutions = {
            "@@FLAKE_DIR@@": shell.quote(rctx.attr.flake_dir),
            "@@HASH@@": shell.quote(pins["hash"]),
            "@@LD_LIBRARY_PATH@@": "true" if rctx.attr.ld_library_path else "false",
            "@@NIX_OPTIONS@@": " ".join([
                shell.quote(option)
                for option in nix_config_options(rctx.attr.nix_config)
            ]),
            "@@PACKAGE@@": shell.quote(rctx.attr.package),
            "@@PINNED_PATHS@@": _pinned_path_cases(pins = pins, packages = packages),
            "@@SHELL_PACKAGE@@": shell.quote(rctx.attr.shell_package),
        },
        executable = True,
    )
    rctx.file("env.bash", _env_bash(rctx, pins), executable = False)
    rctx.file(
        "BUILD.bazel",
        """\
exports_files(
    [
        "bazel",
        "env.bash",
    ],
    visibility = ["//visibility:public"],
)
        """,
        executable = False,
    )

bazel_wrapper_repo = repository_rule(
    implementation = _bazel_wrapper_repo_impl,
    attrs = {
        "flake_dir": attr.string(
            doc = "Directory of the flake, relative to the workspace root",
        ),
        "ld_library_path": attr.bool(
            doc = "`lib/` of `package` is the `LD_LIBRARY_PATH`",
        ),
        "nix_config": attr.string_dict(
            doc = "Nix settings for `nix build`",
        ),
        "package": attr.string(
            doc = "`bin/` of this package of the flake is the `PATH`. If " +
                  "empty, the repository fails to fetch.",
        ),
        "pins": attr.string(
            doc = "JSON of the NAR hash of the flake directory and the store " +
                  "paths of its packages for each system",
        ),
        "shell_package": attr.string(
            doc = "`bin/bash` of this package of the flake is the shell " +
                  "executable",
        ),
    },
    doc = "Generates `tools/bazel` to run Bazel with the packages of a flake",
)
