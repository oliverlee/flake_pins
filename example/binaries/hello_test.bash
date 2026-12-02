#!/usr/bin/env bash
set -euo pipefail

[[ "$("$HELLO")" == "Hello, world!" ]]
