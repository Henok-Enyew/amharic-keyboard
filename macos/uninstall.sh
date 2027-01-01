#!/usr/bin/env bash
# Remove Amharic Phonetic from the input menu and delete it.
set -euo pipefail

DEST="${HOME}/Library/Input Methods/AmharicPhonetic.app"

if [[ -x "${DEST}/Contents/MacOS/AmharicPhonetic" ]]; then
  "${DEST}/Contents/MacOS/AmharicPhonetic" --uninstall || true
fi
pkill -x AmharicPhonetic 2>/dev/null || true
rm -rf "${DEST}"
echo "==> Removed Amharic Phonetic"
