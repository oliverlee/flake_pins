#!/usr/bin/env bash
#
# Writes the lockfile of 'example/' for one Bazel version to '$OUT', starting
# from '$LOCKFILE' relative to 'example/'.

set -euo pipefail

cd example

if [[ "$LOCKFILE" != MODULE.bazel.lock ]]; then
  cp "$LOCKFILE" MODULE.bazel.lock
fi

log="$(mktemp)"
# shellcheck disable=SC2086
if ! "$BIT_BAZEL_BINARY" mod deps $BAZEL_OPTS --lockfile_mode=update > /dev/null 2> "$log"; then
  cat "$log" >&2
  exit 1
fi

cp MODULE.bazel.lock "$OUT"
