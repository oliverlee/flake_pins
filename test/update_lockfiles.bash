#!/usr/bin/env bash
#
# Runs `bazelisk run` on each argument, e.g. `//test:update_lockfile_9.x`.

set -euo pipefail

cd "$BUILD_WORKSPACE_DIRECTORY"
for target in "$@"; do
  log="$(mktemp)"
  if ! bazelisk run \
    --announce_rc=False \
    --ui_event_filters=-info \
    --show_progress=False \
    --show_result=0 \
    "$target" \
    > "$log" 2>&1; then
    cat "$log" >&2
    exit 1
  fi
  echo "updated the lockfile of $target"
done
