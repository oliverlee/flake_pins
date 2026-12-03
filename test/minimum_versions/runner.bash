#!/usr/bin/env bash
#
# Runs `bazel test` in the flake_pins example with the minimum Bazel version.
# The dependencies of `flake_pins` at the versions in its 'MODULE.bazel', from
# '$DEPS_FILE', replace the `bazel_dep`s in 'MODULE.bazel' of the example. Fails
# if a dependency resolves above the version that `flake_pins` requests.

set -euo pipefail

# `inject_repo` names repos of the deleted `bazel_dep`s, e.g. `rules_cc`.
# buildozer exits with 3 when it doesn't change a file.
"$RUNFILES_DIR/$BUILDOZER" 'delete' -:%bazel_dep -:%inject_repo \
  < MODULE.bazel > MODULE.bazel.new || (($? == 3))
{
  cat MODULE.bazel.new "$RUNFILES_DIR/$DEPS_FILE"
  echo 'bazel_dep(name = "flake_pins")'
} > MODULE.bazel
rm MODULE.bazel.new

# `multiple_outputs/` loads `rules_cc`, which `flake_pins` doesn't depend on.
exec "$BIT_BAZEL_BINARY" test \
  --config=bazel7 \
  --lockfile_mode=off \
  --check_direct_dependencies=error \
  --deleted_packages=multiple_outputs \
  //...
