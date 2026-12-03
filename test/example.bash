#!/usr/bin/env bash
#
# Runs `bazel test` on the tests of an example.
#
# Arguments, e.g. from `--test_arg`, replace the target patterns.

set -euo pipefail

if (($# == 0)); then
  set -- //...
fi

# shellcheck disable=SC2086
exec "$BIT_BAZEL_BINARY" test $BAZEL_TEST_OPTS "$@"
