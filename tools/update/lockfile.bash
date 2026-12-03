#!/usr/bin/env bash

set -euo pipefail

log="$(mktemp)"
# shellcheck disable=SC2086
if ! "$BIT_BAZEL_BINARY" mod deps $BAZEL_OPTS --lockfile_mode=update > /dev/null 2> "$log"; then
  cat "$log" >&2
  exit 1
fi

cp MODULE.bazel.lock "$OUT"
