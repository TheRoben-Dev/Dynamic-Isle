#!/bin/bash
# Builds the SwiftPM executable and wraps it in an ad-hoc signed .app bundle.
# Usage: scripts/bundle.sh [debug|release]
set -euo pipefail
cd "$(dirname "$0")/.."

CONFIG="${1:-debug}"
swift build -c "$CONFIG"
BIN_DIR="$(swift build -c "$CONFIG" --show-bin-path)"

APP="build/DynamicIsle.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$BIN_DIR/DynamicIsle" "$APP/Contents/MacOS/DynamicIsle"
cp Resources/Info.plist "$APP/Contents/Info.plist"
mkdir -p "$APP/Contents/Resources"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"

# Now Playing via MediaRemote: bundle the adapter if scripts/build-mediaremote-adapter.sh has been run.
# Without it the app falls back to AppleScript for Music and Spotify.
if [ -d build/adapter/MediaRemoteAdapter.framework ]; then
    mkdir -p "$APP/Contents/Resources"
    cp -R build/adapter/MediaRemoteAdapter.framework build/adapter/MediaRemoteAdapterTestClient \
        build/adapter/mediaremote-adapter.pl "$APP/Contents/Resources/"
fi
codesign --force --sign - "$APP"

echo "Built $APP"
