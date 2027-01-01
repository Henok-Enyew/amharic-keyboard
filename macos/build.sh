#!/usr/bin/env bash
# Build AmharicPhonetic.app (Apple silicon and Intel) into macos/build/.
# Needs Apple's Command Line Tools: xcode-select --install
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "${HERE}")"
OUT="${HERE}/build"
APP="${OUT}/AmharicPhonetic.app"
MIN_MACOS="13.0"

command -v xcrun >/dev/null 2>&1 || { echo "Install Apple's Command Line Tools first: xcode-select --install" >&2; exit 1; }

rm -rf "${APP}"
mkdir -p "${APP}/Contents/MacOS" "${APP}/Contents/Resources"

for arch in arm64 x86_64; do
  echo "==> Compiling for ${arch}"
  xcrun swiftc -O -target "${arch}-apple-macos${MIN_MACOS}" \
    "${HERE}"/Sources/*.swift -o "${OUT}/AmharicPhonetic-${arch}"
done
lipo -create -output "${APP}/Contents/MacOS/AmharicPhonetic" \
  "${OUT}/AmharicPhonetic-arm64" "${OUT}/AmharicPhonetic-x86_64"
rm -f "${OUT}"/AmharicPhonetic-{arm64,x86_64}

cp "${HERE}/Info.plist" "${APP}/Contents/Info.plist"
cp "${REPO_ROOT}/engine/rules.json" "${APP}/Contents/Resources/rules.json"
cp -R "${HERE}/Resources/." "${APP}/Contents/Resources/"

codesign --force --sign - "${APP}"
echo "==> Built ${APP}"
