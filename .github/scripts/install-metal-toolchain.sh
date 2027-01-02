#!/usr/bin/env bash
set -euo pipefail

probe_metal() {
  compiler="$(xcrun --find metal)" && "$compiler" --version
}

if ! probe_metal; then
  xcodebuild -downloadComponent MetalToolchain
  # Wait for cryptexd to finish mounting the newly downloaded Metal toolchain asset.
  max_attempts="${METAL_TOOLCHAIN_VERIFY_ATTEMPTS:-15}"
  retry_delay="${METAL_TOOLCHAIN_VERIFY_DELAY_SECONDS:-2}"
  attempt=1
  while ! probe_metal; do
    if (( attempt >= max_attempts )); then
      exit 1
    fi
    attempt=$((attempt + 1))
    sleep "$retry_delay"
  done
fi
printf 'compiler=%s\n' "$compiler" >> "$GITHUB_OUTPUT"
