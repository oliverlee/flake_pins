#!/usr/bin/env bash
set -euo pipefail

# Tests that private/pins_test.bash passes when the pins match the generated
# pins, and fails with the update command when they differ.

pins="$TEST_TMPDIR/pins.json"
generated="$TEST_TMPDIR/pins.generated.json"
echo '{ "hash": "a" }' > "$pins"

function pins_test
{
  PINS=$pins GENERATED=$generated UPDATE=//:pins.update "$PINS_TEST" 2>&1
}

echo '{ "hash": "a" }' > "$generated"
if ! output=$(pins_test); then
  echo "FAIL matching pins:" >&2
  echo "$output" >&2
  exit 1
fi
echo "PASS matching pins"

echo '{ "hash": "b" }' > "$generated"
if output=$(pins_test); then
  echo "FAIL different pins: pins_test.bash passed" >&2
  exit 1
fi
if [[ "$output" != *'Run `bazel run //:pins.update`'* ]]; then
  echo "FAIL different pins: no update command in:" >&2
  echo "$output" >&2
  exit 1
fi
echo "PASS different pins"
