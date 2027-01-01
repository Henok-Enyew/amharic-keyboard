#!/usr/bin/env bash
# Check the Swift port against the Python composer (no install needed).
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUT="${HERE}/build"
mkdir -p "${OUT}"
xcrun swiftc -O "${HERE}/Sources/Composer.swift" "${HERE}/Sources/TypingSession.swift" \
  "${HERE}/tests/cli/main.swift" -o "${OUT}/composer-test"
python3 -I "${HERE}/tests/parity.py" "${OUT}/composer-test"
