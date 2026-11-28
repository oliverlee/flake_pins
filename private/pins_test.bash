#!/usr/bin/env bash
set -euo pipefail

if ! diff -u "$PINS" "$GENERATED"; then
  echo "Run \`bazel run $UPDATE\` to update $PINS." >&2
  exit 1
fi
