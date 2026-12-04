# `bazel_wrapper` examples

Each example tracks `MODULE.bazel.lock` for the Bazel version in
`.bazelversion`, and lockfiles of other tested versions in `lockfiles/`. Each
Bazel version writes its own lockfile format. To run an example with another
version, copy its lockfile first, e.g. for Bazel 7.1.0:

```
cp lockfiles/bazel710.MODULE.bazel.lock MODULE.bazel.lock
USE_BAZEL_VERSION=7.1.0 bazelisk test //...
```

`bazelisk run //tools/lockfile:update_all` from the repository root updates
example lockfiles.
