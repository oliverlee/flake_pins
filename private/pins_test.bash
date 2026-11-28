#!/usr/bin/env bash
set -euo pipefail

# Compares the files in bash, which doesn't require `diff` on the PATH.
pins=$(<"$PINS")
generated=$(<"$GENERATED")
if [[ "$pins" != "$generated" ]]; then
  echo "$PINS differs from the generated pins:" >&2
  echo "$generated" >&2
  echo "Run \`bazel run $UPDATE\` to update $PINS." >&2
  exit 1
fi
