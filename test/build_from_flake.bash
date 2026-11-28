#!/usr/bin/env bash
#
# Runs the tests of 'example/multiple_outputs/' without the pins of the flake,
# which builds every output of `@zlib` from the flake instead of fetching it.
# `zlib_pinned_test` checks that the built store paths match 'pins.json'.

set -euo pipefail

cd example

sed -i.bak '/^    pins = "\/\/:pins.json",$/d' MODULE.bazel
rm MODULE.bazel.bak
if grep -E '^ +pins = ' MODULE.bazel; then
  echo "MODULE.bazel still sets the pins of the flake" >&2
  exit 1
fi

# shellcheck disable=SC2086
exec "$BIT_BAZEL_BINARY" test $BAZEL_TEST_OPTS //multiple_outputs/...
