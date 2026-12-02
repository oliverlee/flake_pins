#!/usr/bin/env bash
#
# Copies a lockfile in the runfiles to a path in the workspace of `bazel run`.

set -euo pipefail

cat "$1" > "$BUILD_WORKSPACE_DIRECTORY/$2"
echo "updated $2"
