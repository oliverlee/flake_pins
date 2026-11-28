#!/usr/bin/env bash
set -euo pipefail

cat "$GENERATED" > "${BUILD_WORKSPACE_DIRECTORY}/${PINS}"
