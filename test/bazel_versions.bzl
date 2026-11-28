"""
Versions of Bazel for the integration tests.
"""

visibility([
    "//test/...",
    "//tools/lockfile/...",
])

# the versions of Bazel and their flags, starting with the minimum version
#
# `inject_repo` needs Bazel 7.4.0.
#
# `facts` is whether the version records facts, which needs Bazel 8.5.
#
# `--experimental_remote_repo_contents_cache` keeps reproducible repos, e.g.
# registry modules, in the remote cache. Bazel 7 doesn't have the flag.
BAZEL_VERSIONS = [
    {
        "facts": False,
        "flags": [
            "--config=bazel7",
            # `multiple_outputs/` needs `inject_repo`
            "--deleted_packages=multiple_outputs",
            "--lockfile_mode=off",
        ],
        "inject_repo": False,
        "lockfile": None,
        "startup_flags": [],
        "version": "7.1.0",
    },
    {
        "facts": False,
        "flags": [
            "--config=bazel7",
            "--lockfile_mode=off",
        ],
        "inject_repo": True,
        "lockfile": None,
        "startup_flags": [],
        "version": "7.4.0",
    },
    {
        "facts": True,
        "flags": [
            "--config=bazel8",
            "--lockfile_mode=error",
        ],
        "inject_repo": True,
        "lockfile": "MODULE.bazel.lock",
        "startup_flags": ["--experimental_remote_repo_contents_cache"],
        "version": "pinned",
    },
    {
        "facts": True,
        "flags": [
            "--config=bazel8",
            "--lockfile_mode=error",
        ],
        "inject_repo": True,
        "lockfile": "lockfiles/bazel8x.MODULE.bazel.lock",
        "startup_flags": ["--experimental_remote_repo_contents_cache"],
        "version": "8.x",
    },
    {
        "facts": True,
        "flags": [
            "--config=bazel9",
            "--lockfile_mode=error",
        ],
        "inject_repo": True,
        "lockfile": "lockfiles/bazel9x.MODULE.bazel.lock",
        "startup_flags": ["--experimental_remote_repo_contents_cache"],
        "version": "9.x",
    },
]
