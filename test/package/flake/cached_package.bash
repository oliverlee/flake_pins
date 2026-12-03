#!/usr/bin/env bash
#
# Prints the store path of the `cached` package of the flake in '$1' for the
# test named '$2', which the test fetches from oliverlee.cachix.org.

set -euo pipefail

# a `path:` flake can't use a path with a symlink in it, e.g. '/var' on macOS
dir="$(cd "$(mktemp -d)" && pwd -P)"
cp "$1" "$dir/flake.nix"
printf %s "$2" > "$dir/name"
nix build --no-link --print-out-paths "path:$dir#cached^data"
