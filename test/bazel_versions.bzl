"""
Versions of Bazel for the integration tests.
"""

visibility(["//test/..."])

# the versions of Bazel and their flags, starting with the minimum version
#
# `--experimental_remote_repo_contents_cache` keeps reproducible repos, e.g.
# registry modules, in the remote cache. Bazel 7.1.0 doesn't have the flag.
BAZEL_VERSIONS = [
    {
        "flags": [
            "--config=bazel7",
            "--lockfile_mode=off",
        ],
        "startup_flags": [],
        "version": "7.1.0",
    },
    {
        "flags": ["--config=bazel8"],
        "startup_flags": ["--experimental_remote_repo_contents_cache"],
        "version": "pinned",
    },
    {
        "flags": [
            "--config=bazel8",
            "--lockfile_mode=off",
        ],
        "startup_flags": ["--experimental_remote_repo_contents_cache"],
        "version": "8.x",
    },
    {
        "flags": [
            "--config=bazel9",
            "--lockfile_mode=off",
        ],
        "startup_flags": ["--experimental_remote_repo_contents_cache"],
        "version": "9.x",
    },
]
