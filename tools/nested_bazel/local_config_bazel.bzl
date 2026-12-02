"""
Repository rule with the workspace root and the output base of Bazel.
"""

visibility("private")

_PATHS_BZL = """\
ENV = {env}
OUTPUT_BASE = {output_base}
WORKSPACE_ROOT = {workspace_root}
"""

# the environment of the nested Bazel in an action, e.g. for 'nix'
_ENV = [
    "HOME",
    "NIX_SSL_CERT_FILE",
    "PATH",
    "XDG_CACHE_HOME",
]

def _local_config_bazel_impl(rctx):
    env = {name: rctx.getenv(name) for name in _ENV}
    rctx.file("paths.bzl", _PATHS_BZL.format(
        env = repr({name: value for name, value in env.items() if value != None}),
        # the directory of this repository is '<output_base>/external/<name>'
        output_base = repr(str(rctx.path(".").dirname.dirname)),
        workspace_root = repr(str(rctx.workspace_root)),
    ))
    rctx.file("BUILD.bazel", "")

local_config_bazel = repository_rule(
    implementation = _local_config_bazel_impl,
)
