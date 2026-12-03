"""
Package tests of `test/package/`.
"""

visibility(["//test/package/..."])

PACKAGE_TESTS = [
    {
        "expect": "fetch",
        "file": "data",
        "name": "fetch_cached",
        "needs_lockfile": True,
        "output": "data",
        "package": "cached",
    },
    {
        "expect": "build",
        "file": "data",
        "name": "build_uncached",
        "needs_lockfile": False,
        "output": "data",
        "package": "build-test",
    },
    {
        "expect": "build",
        "file": "data",
        "name": "build_uncached_with_lockfile",
        "needs_lockfile": True,
        "output": "data",
        "package": "build-test",
    },
    {
        "expect": "fail",
        "file": "data",
        "name": "require_cache_fetch_uncached",
        "needs_lockfile": False,
        "output": "data",
        "package": "build-test",
    },
]
