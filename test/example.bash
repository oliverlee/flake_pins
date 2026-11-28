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

# `inject_repo` requires Bazel 7.4
if [[ -z "$INJECT_REPO" ]]; then
  sed -i.bak '/^inject_repo(/d' MODULE.bazel
  rm MODULE.bazel.bak
fi

# shellcheck disable=SC2086
exec "$BIT_BAZEL_BINARY" test $BAZEL_TEST_OPTS "$@"
