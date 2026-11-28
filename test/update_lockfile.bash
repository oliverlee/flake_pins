#!/usr/bin/env bash
#
# Writes the lockfile of 'example/' for one Bazel version, '$LOCKFILE' relative
# to 'example/', to the workspace of `bazel run`.

set -euo pipefail

cd example

# Start from the lockfile of this version.
lockfile="$BUILD_WORKSPACE_DIRECTORY/example/$LOCKFILE"
mkdir -p "$(dirname "$lockfile")"
touch "$lockfile"
cp "$lockfile" MODULE.bazel.lock

# shellcheck disable=SC2086
"$BIT_BAZEL_BINARY" mod deps $BAZEL_OPTS \
  --lockfile_mode=update \
  --announce_rc=False \
  --show_progress=False \
  --ui_event_filters=-info \
  > /dev/null

cp MODULE.bazel.lock "$lockfile"
