#!/bin/bash
# Builds the vendored MediaRemoteAdapter.framework and test client with clang
# (mirrors Vendor/mediaremote-adapter/CMakeLists.txt, so cmake isn't required).
# scripts/bundle.sh copies the result into the app when build/adapter exists.
# Usage: scripts/build-mediaremote-adapter.sh [OUTPUT_DIR]
set -euo pipefail
cd "$(dirname "$0")/.."

SRC="Vendor/mediaremote-adapter"
OUT="${1:-build/adapter}"
FW="$OUT/MediaRemoteAdapter.framework"
ARCHS=(-arch arm64 -arch x86_64)

rm -rf "$FW"
mkdir -p "$FW/Versions/A/Resources"

clang "${ARCHS[@]}" -dynamiclib -fobjc-arc -fvisibility=default -w \
    -I "$SRC/include" -I "$SRC/src" \
    -framework Foundation -framework AppKit -framework UniformTypeIdentifiers \
    -install_name "@rpath/MediaRemoteAdapter.framework/Versions/A/MediaRemoteAdapter" \
    -o "$FW/Versions/A/MediaRemoteAdapter" \
    "$SRC"/src/adapter/*.m "$SRC"/src/private/MediaRemote.m "$SRC"/src/utility/*.m

cat > "$FW/Versions/A/Resources/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key><string>com.vandenbe.MediaRemoteAdapter</string>
    <key>CFBundleName</key><string>MediaRemoteAdapter</string>
    <key>CFBundleExecutable</key><string>MediaRemoteAdapter</string>
    <key>CFBundlePackageType</key><string>FMWK</string>
    <key>CFBundleShortVersionString</key><string>0.1</string>
    <key>CFBundleVersion</key><string>0.1.0</string>
</dict>
</plist>
PLIST
ln -s A "$FW/Versions/Current"
ln -s Versions/Current/MediaRemoteAdapter "$FW/MediaRemoteAdapter"
ln -s Versions/Current/Resources "$FW/Resources"
codesign --force --sign - "$FW"

clang "${ARCHS[@]}" -fobjc-arc -w -I "$SRC/src/test" \
    -framework Foundation -framework MediaPlayer \
    -o "$OUT/MediaRemoteAdapterTestClient" \
    "$SRC"/src/test/main.m "$SRC"/src/test/NowPlayingTest.m
codesign --force --sign - "$OUT/MediaRemoteAdapterTestClient"

cp "$SRC/bin/mediaremote-adapter.pl" "$OUT/"
echo "Built $OUT"
