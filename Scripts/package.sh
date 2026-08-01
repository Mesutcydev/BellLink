#!/bin/bash
# Build Bell Link for direct website distribution (no App Store, no Developer ID).
# Produces:
#   dist/Bell Link.app        (ad-hoc signed)
#   dist/BellLink-macOS.zip   (for direct download)
#   dist/BellLink-macOS.dmg   (optional convenience)
set -euo pipefail

cd "$(dirname "$0")/.."
ROOT="$(pwd)"
DIST="$ROOT/dist"
APP_NAME="Bell Link"
APP="$DIST/$APP_NAME.app"

echo "== Generating Xcode project =="
xcodegen generate

echo "== Building Release (universal: arm64 + x86_64) =="
xcodebuild -project BellLink.xcodeproj \
  -scheme BellLink \
  -configuration Release \
  -derivedDataPath build \
  -quiet build \
  ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO

BUILT_APP="build/Build/Products/Release/$APP_NAME.app"
test -d "$BUILT_APP"

echo "== Ad-hoc signing =="
rm -rf "$APP"
ditto "$BUILT_APP" "$APP"
codesign --force --sign - "$APP"

echo "== Packaging =="
mkdir -p "$DIST"
rm -f "$DIST/BellLink-macOS.zip"
ditto -c -k --keepParent "$APP" "$DIST/BellLink-macOS.zip"

if command -v hdiutil >/dev/null 2>&1; then
  rm -f "$DIST/BellLink-macOS.dmg"
  STAGING="$ROOT/.dmg-staging"
  rm -rf "$STAGING" && mkdir -p "$STAGING"
  ditto "$APP" "$STAGING/$APP_NAME.app"
  ln -s /Applications "$STAGING/Applications"
  hdiutil create -volname "Bell Link" -srcfolder "$STAGING" \
    -ov -format UDZO "$DIST/BellLink-macOS.dmg" >/dev/null
  rm -rf "$STAGING"
fi

echo "== Done =="
ls -lh "$DIST"
echo
echo "NOTICE: The app is ad-hoc signed and NOT notarized (no paid Apple Developer"
echo "account), so macOS Gatekeeper blocks the first launch. Users must"
echo "right-click the app (or the zip's app) and choose Open, then confirm."
