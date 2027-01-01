#!/usr/bin/env bash
# Install Amharic Phonetic for the current user (no sudo) and add it to the
# input menu. Works from the release zip or from a clone (builds first).
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEST_DIR="${HOME}/Library/Input Methods"
DEST="${DEST_DIR}/AmharicPhonetic.app"

if [[ -d "${HERE}/AmharicPhonetic.app" ]]; then
  SRC="${HERE}/AmharicPhonetic.app"
else
  [[ -x "${HERE}/build.sh" ]] && "${HERE}/build.sh"
  SRC="${HERE}/build/AmharicPhonetic.app"
fi
[[ -d "${SRC}" ]] || { echo "AmharicPhonetic.app not found next to install.sh" >&2; exit 1; }

echo "==> Installing to ${DEST}"
pkill -x AmharicPhonetic 2>/dev/null || true
mkdir -p "${DEST_DIR}"
rm -rf "${DEST}"
cp -R "${SRC}" "${DEST}"
# A browser download marks the app as quarantined, which stops macOS loading it.
xattr -dr com.apple.quarantine "${DEST}" 2>/dev/null || true

if "${DEST}/Contents/MacOS/AmharicPhonetic" --install; then
  echo "==> Done. Pick Amharic Phonetic from the input menu in the menu bar"
  echo "    (or press Control+Space), then type selam to get ሰላም."
else
  echo "==> Installed, but macOS didn't add it to the input menu yet."
  echo "    Open System Settings > Keyboard > Text Input > Edit, click +,"
  echo "    choose Amharic, then Amharic Phonetic. If it isn't listed, log out and back in."
fi
