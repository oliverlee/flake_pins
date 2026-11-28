#!/usr/bin/env bash
set -euo pipefail

echo "$(<"$GENERATED")" > "${BUILD_WORKSPACE_DIRECTORY}/${PINS}"
