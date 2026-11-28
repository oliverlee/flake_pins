#!/usr/bin/env bash
set -euo pipefail

# Fails unless each argument is a file in a store path that pins.json pins.

for file in "$@"; do
  store_path=$(realpath "$file" | cut -d/ -f1-4)
  if ! grep -q "\"${store_path}\"" "$PINS"; then
    echo "$file is in $store_path, which $PINS doesn't pin" >&2
    exit 1
  fi
done
