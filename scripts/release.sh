#!/usr/bin/env bash
# Publish a release with both downloads, from a Mac: scripts/release.sh v1.2.1
# The README links to these files, so their download counts are the install count.
set -euo pipefail

TAG="${1:?usage: scripts/release.sh vX.Y.Z}"
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${REPO_ROOT}"

[[ -z "$(git status --porcelain)" ]] || { echo "Commit your changes first." >&2; exit 1; }
git fetch -q origin main
[[ "$(git rev-parse HEAD)" == "$(git rev-parse origin/main)" ]] || { echo "Push main first; the release is built from it." >&2; exit 1; }

macos/test.sh
if python3 -c 'import pytest' 2>/dev/null; then python3 -m pytest -q; fi
macos/build.sh

DIST="$(mktemp -d)"
git archive --format=tar.gz --prefix=amharic-keyboard/ -o "${DIST}/amharic-keyboard-linux.tar.gz" HEAD
mkdir "${DIST}/AmharicPhonetic-macOS"
cp -R macos/build/AmharicPhonetic.app macos/install.sh macos/uninstall.sh "${DIST}/AmharicPhonetic-macOS/"
# No extended attributes: unzip would write them into the app as ._ files and break its signature.
(cd "${DIST}" && ditto -c -k --norsrc --noextattr --noacl --keepParent AmharicPhonetic-macOS AmharicPhonetic-macOS.zip)
mkdir "${DIST}/check"
unzip -q "${DIST}/AmharicPhonetic-macOS.zip" -d "${DIST}/check"
codesign --verify --deep --strict "${DIST}/check/AmharicPhonetic-macOS/AmharicPhonetic.app"

gh release create "${TAG}" --target "$(git rev-parse HEAD)" \
  --title "Amharic Phonetic ${TAG#v}" \
  --notes "Linux: amharic-keyboard-linux.tar.gz. macOS 13 or later: AmharicPhonetic-macOS.zip. Install steps are in the README." \
  "${DIST}/amharic-keyboard-linux.tar.gz" "${DIST}/AmharicPhonetic-macOS.zip"
rm -rf "${DIST}"
