#!/usr/bin/env bash
#
# Runs `bazel test` on the tests in 'example/', including the `manual`
# `pins_test`.
#
# Arguments, e.g. from `--test_arg`, replace the target patterns.

set -euo pipefail

if (($# == 0)); then
  set -- //... //:pins_test
fi

cd example
# shellcheck disable=SC2086
exec "$BIT_BAZEL_BINARY" test $BAZEL_TEST_OPTS "$@"
