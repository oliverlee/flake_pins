#!/usr/bin/env bash
#
# Copies $1 to $2 in the workspace of `bazelisk run`. With a third argument,
# `executable`, $2 is executable.

set -euo pipefail

cat "$1" > "$BUILD_WORKSPACE_DIRECTORY/$2"
if [[ "${3-}" == executable ]]; then
  chmod +x "$BUILD_WORKSPACE_DIRECTORY/$2"
fi
echo "updated $2"
