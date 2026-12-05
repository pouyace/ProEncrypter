#!/usr/bin/env bash
# Builds a release binary and wraps it in a double-clickable ProEncrypter.app bundle.
# Usage: scripts/build-app.sh            -> build/ProEncrypter.app
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="ProEncrypter"
BUILD_DIR="$ROOT/build"
APP_DIR="$BUILD_DIR/$APP_NAME.app"
RESOURCES_DIR="$APP_DIR/Contents/Resources"
VERSION="${VERSION:-1.0.0}"

# Converts a 1024×1024 PNG into a multi-resolution .icns file.
make_icns() {
    local source_png="$1" output_icns="$2"
    local iconset
    iconset="$(mktemp -d)/icon.iconset"
    mkdir -p "$iconset"
    for size in 16 32 128 256 512; do
        sips -z "$size" "$size" "$source_png" --out "$iconset/icon_${size}x${size}.png" >/dev/null
        local double=$((size * 2))
        sips -z "$double" "$double" "$source_png" --out "$iconset/icon_${size}x${size}@2x.png" >/dev/null
    done
    iconutil -c icns "$iconset" -o "$output_icns"
}

cd "$ROOT"
swift build -c release --product "$APP_NAME"
swift build -c release --product pxenc
BIN_DIR="$(swift build -c release --show-bin-path)"

rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$RESOURCES_DIR"
cp "$BIN_DIR/$APP_NAME" "$APP_DIR/Contents/MacOS/$APP_NAME"
# The command-line tool ships inside the app; README explains how to link it into PATH.
mkdir -p "$APP_DIR/Contents/Helpers"
cp "$BIN_DIR/pxenc" "$APP_DIR/Contents/Helpers/pxenc"
cp "$ROOT/Resources/Info.plist" "$APP_DIR/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$APP_DIR/Contents/Info.plist"

make_icns "$ROOT/Resources/Icons/AppIcon.png" "$RESOURCES_DIR/AppIcon.icns"
make_icns "$ROOT/Resources/Icons/DocumentIcon.png" "$RESOURCES_DIR/DocumentIcon.icns"

# String tables (en, fa). SwiftUI and String(localized:) look them up in the main bundle.
cp -R "$ROOT/Resources/Localization/"*.lproj "$RESOURCES_DIR/"

# Ad-hoc signature so Gatekeeper lets the locally built app launch.
codesign --force --deep --sign - "$APP_DIR"

echo "Built $APP_DIR"
