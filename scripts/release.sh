#!/bin/bash
# Builds a release of Dynamic Isle and packages it as a DMG with an Applications shortcut.
# Usage: scripts/release.sh VERSION [BUILD_NUMBER]
#   e.g. scripts/release.sh 0.1.0      -> build/release/DynamicIsle-0.1.0.dmg
# The app is ad-hoc signed (no Developer ID yet), so first launch needs right-click > Open.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${1:?usage: scripts/release.sh VERSION [BUILD_NUMBER]}"
BUILD="${2:-$(git rev-list --count HEAD)}"
OUT="build/release"
APP="build/DynamicIsle.app"
DMG="$OUT/DynamicIsle-$VERSION.dmg"

# Now Playing needs the MediaRemote adapter inside the app.
[ -d build/adapter/MediaRemoteAdapter.framework ] || scripts/build-mediaremote-adapter.sh
scripts/bundle.sh release

/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $BUILD" "$APP/Contents/Info.plist"
# Re-sign after editing Info.plist; --deep covers the bundled adapter framework and test client.
codesign --force --deep --sign - "$APP"
codesign --verify --deep --strict "$APP"

STAGING="$(mktemp -d)"
trap 'rm -rf "$STAGING"' EXIT
cp -R "$APP" "$STAGING/Dynamic Isle.app"
ln -s /Applications "$STAGING/Applications"

mkdir -p "$OUT"
rm -f "$DMG"
hdiutil create -volname "Dynamic Isle $VERSION" -srcfolder "$STAGING" -fs HFS+ -format UDZO -ov "$DMG" >/dev/null
shasum -a 256 "$DMG"
echo "Built $DMG (version $VERSION, build $BUILD)"
