"""Module extension that fetches Nix flake packages from pinned store paths."""

load("//private:flake_dir.bzl", "flake_dir")
load("//private:flake_package.bzl", "flake_package")
load("//private:hub.bzl", "hub")
load("//private:nix.bzl", "nix")

_flake = tag_class(
    attrs = {
        "name": attr.string(
            mandatory = True,
            doc = "Name of the hub repository of the flake, which `package` " +
                  "tags of this module also use for the flake",
        ),
        "flake_file": attr.label(
            mandatory = True,
            doc = "`flake.nix` of the flake. Every file in its directory " +
                  "is part of the flake.",
        ),
        "nix_options": attr.string_list(
            doc = "Options to `nix build` for fetching and building the " +
                  "packages, e.g. `--option extra-substituters <url>`",
        ),
    },
    doc = "Declares a flake",
)

_package = tag_class(
    attrs = {
        "name": attr.string(
            mandatory = True,
            doc = "Name of the package in the hub repository",
        ),
        "binaries": attr.string_list(
            doc = "Executables in `bin/` of the `out` output. Each one is " +
                  "a `native_binary` target with the name of the " +
                  "executable.",
        ),
        "build_file_content": attr.string(
            doc = "Content of the `BUILD.bazel` file of the repository, " +
                  "instead of the `binaries` targets",
        ),
        "flake": attr.string(
            mandatory = True,
            doc = "Name of a `flake` tag of this module",
        ),
        "outputs": attr.string_list(
            default = ["out"],
            doc = "Outputs of the package, e.g. `dev` for the headers of a " +
                  "library. The contents of `out` are at the root of the " +
                  "repository, and every other output is a directory named " +
                  "after it, e.g. `lib/libz.so` of `out` and " +
                  "`dev/include/zlib.h` of `dev`.",
        ),
        "package": attr.string(
            doc = "Name of the package in the `packages` output of the " +
                  "flake. Defaults to `name`.",
        ),
        "repo_name": attr.string(
            doc = "Name of the repository of the package, for `use_repo`. " +
                  "Defaults to `<flake>__<name>`. The hub repository still " +
                  "aliases `targets`, which may then be empty with " +
                  "`build_file_content`.",
        ),
        "targets": attr.string_list(
            doc = "Targets of `build_file_content` that the hub repository " +
                  "aliases. Required with `build_file_content`, unless " +
                  "`repo_name` is set.",
        ),
    },
    doc = (
        "Declares a package of a flake, whose targets are in the hub " +
        "repository of the flake, e.g. `@<flake>//<name>`"
    ),
)

_PINS_NIX = Label("//private:pins.nix")

# Evaluating the pins evaluates the flake for every system it lists, which
# fetches its inputs, e.g. nixpkgs.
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

def _pins(mctx, flake, facts):
    """Returns the pins of a flake from the facts, or generates them.

    Args:
      mctx: The module context.
      flake: The `flake` tag.
      facts: Facts of a previous evaluation of the extension.

    Returns:
      A tuple of the NAR hash of the flake and its pins.
    """

    # a `path:` flake can't use a path with a symlink in it, e.g. a module
    # added with `local_path_override`
    dir = mctx.path(flake.flake_file).realpath.dirname

    scan = _eval(mctx, "scan", dir)

    # watch files in the main module (falsey `repo_name`)
    if not flake.flake_file.repo_name:
        for scanned_dir in scan["dirs"]:
            mctx.path(scanned_dir).readdir(watch = "yes")
        for file in scan["files"]:
            mctx.watch(file)

    hash = scan["hash"]
    pins = facts[hash] if hash in facts else _eval(mctx, "pins", dir)
    return hash, pins

def _package_pins(pins, package):
    """Returns the pins of a flake, with only the store paths of one package.

    Args:
      pins: The pins of the flake.
      package: Name of the package in the `packages` output of the flake.

    Returns:
      The pins, in the same structure.
    """
    return {
        "hash": pins["hash"],
        "paths": {
            system: {package: packages[package]}
            for system, packages in pins["paths"].items()
            if package in packages
        },
    }

def _build_file_content(package):
    if package.build_file_content:
        return package.build_file_content
    if not package.binaries:
        fail("package {} sets neither binaries nor build_file_content".format(
            package.name,
        ))
    if "out" not in package.outputs:
        fail("package {} sets binaries without the out output".format(
            package.name,
        ))

    return "\n".join(
        ['load("@bazel_skylib//rules:native_binary.bzl", "native_binary")'] +
        [
            """\
native_binary(
    name = "{binary}",
    src = "bin/{binary}",
    out = "{binary}",
    visibility = ["//visibility:public"],
)
            """.format(binary = b)
            for b in package.binaries
        ],
    )

def _targets(module, package):
    """Returns the targets of a package that the hub repository aliases.

    Args:
      module: The module that declares the package.
      package: The `package` tag.

    Returns:
      A list of target names in the root package of the package's repository.
    """
    if not package.build_file_content:
        if package.targets:
            fail((
                "module {} sets `targets` of package {} without " +
                "`build_file_content`"
            ).format(module.name, package.name))
        return package.binaries

    if not package.targets and not package.repo_name:
        fail((
            "module {} sets `build_file_content` of package {} without " +
            "`targets` or `repo_name`"
        ).format(module.name, package.name))
    return package.targets

def _claim(repos, *, module, name):
    """Records the name of a repository that the extension creates.

    Args:
      repos: Module that claims each repository name.
      module: The module that declares the repository.
      name: Name of the repository.
    """

    # The modules that use the extension share one namespace of repositories.
    # A module can give its repositories their own namespace with
    # `use_extension(..., isolate = True)`, which requires
    # `--experimental_isolated_extension_usages`.
    if repos.get(name) == module.name:
        fail("module {} declares repository {} more than once".format(
            module.name,
            name,
        ))
    if name in repos:
        fail("modules {} and {} both declare repository {}".format(
            repos[name],
            module.name,
            name,
        ))
    repos[name] = module.name

def _flake_pins_impl(mctx):
    # Bazel 8.5 records facts in `MODULE.bazel.lock`. Earlier versions record
    # pins in the extension-generated repositories by marking the extension as
    # *not* reproducible.
    facts = getattr(mctx, "facts", None)
    recorded = {}

    repos = {}
    for module in mctx.modules:
        flakes = {}
        for flake in module.tags.flake:
            if flake.name in flakes:
                fail("module {} declares flake {} more than once".format(
                    module.name,
                    flake.name,
                ))
            _claim(repos, module = module, name = flake.name)
            flake_dir(flake_file = flake.flake_file)

            hash, flake_pins = _pins(mctx, flake, facts or {})
            recorded[hash] = flake_pins
            flakes[flake.name] = struct(
                pins = flake_pins,
                repos = {},
                tag = flake,
                targets = {},
            )

        for package in module.tags.package:
            if package.flake not in flakes:
                fail("module {} does not declare flake {}".format(
                    module.name,
                    package.flake,
                ))
            flake = flakes[package.flake]
            if package.name in flake.repos:
                fail("flake {} declares package {} more than once".format(
                    package.flake,
                    package.name,
                ))

            repo = package.repo_name or "{}__{}".format(
                package.flake,
                package.name,
            )
            _claim(repos, module = module, name = repo)
            flake.repos[package.name] = repo
            flake.targets[package.name] = _targets(module, package)
            flake_package_name = package.package or package.name
            flake_package(
                name = repo,
                build_file_content = _build_file_content(package),
                flake_file = flake.tag.flake_file,
                nix_options = flake.tag.nix_options,
                outputs = package.outputs,
                package = flake_package_name,
                pins = json.encode(_package_pins(flake.pins, flake_package_name)),
            )

        for name, flake in flakes.items():
            hub(
                name = name,
                repos = flake.repos,
                targets = flake.targets,
            )

    if facts == None:
        # This is reproducible, but we say that it is not in order to record
        # pins in `MODULE.bazel.lock`.
        return mctx.extension_metadata(reproducible = False)

    return mctx.extension_metadata(reproducible = True, facts = recorded)

flake_pins = module_extension(
    implementation = _flake_pins_impl,
    tag_classes = {
        "flake": _flake,
        "package": _package,
    },
    doc = (
        "Fetches the packages of Nix flakes from their pinned store paths, " +
        "and builds a package from its flake if its pin is stale or can't " +
        "be fetched"
    ),
)
