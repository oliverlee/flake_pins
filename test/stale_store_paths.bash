#!/usr/bin/env bash
#
# Adds a package to the flake of the nix_packages example, and writes the log of
# `--lockfile_mode=error` with the stale store paths in 'MODULE.bazel.lock' to
# '$OUT'.

set -euo pipefail

sed -i.bak 's/inherit (pkgs)/inherit (pkgs) jq/' tools/nix/packages.nix

# The test of the log expects the error, so the status is ignored here.
# shellcheck disable=SC2086
"$BIT_BAZEL_BINARY" test $BAZEL_OPTS \
  --lockfile_mode=error \
  //... \
  2>&1 | tee "$OUT" || true
