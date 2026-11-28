#!/usr/bin/env bash
set -euo pipefail

# The repository contains the package that pins.json pins, whether it was
# fetched from a binary cache or built from the flake.
store_path=$(realpath "$HELLO")
store_path=${store_path%/bin/hello}
if ! grep -q "\"${store_path}\"" "$PINS"; then
  echo "$HELLO is $store_path, which $PINS doesn't pin" >&2
  exit 1
fi

[[ "$("$HELLO")" == "Hello, world!" ]]
