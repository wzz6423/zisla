#!/usr/bin/env bash
set -euo pipefail

if ! compiler="$(xcrun --find metal)" || ! "$compiler" --version; then
  xcodebuild -downloadComponent MetalToolchain
  compiler="$(xcrun --find metal)"
  "$compiler" --version
fi
printf 'compiler=%s\n' "$compiler" >> "$GITHUB_OUTPUT"
