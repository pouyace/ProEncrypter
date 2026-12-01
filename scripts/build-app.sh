#!/usr/bin/env bash
# Builds a release binary and wraps it in a double-clickable ProEncrypter.app bundle.
# Usage: scripts/build-app.sh            -> build/ProEncrypter.app
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="ProEncrypter"
BUILD_DIR="$ROOT/build"
APP_DIR="$BUILD_DIR/$APP_NAME.app"
VERSION="${VERSION:-1.0.0}"

cd "$ROOT"
swift build -c release --product "$APP_NAME"
BIN_DIR="$(swift build -c release --show-bin-path)"

rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"
cp "$BIN_DIR/$APP_NAME" "$APP_DIR/Contents/MacOS/$APP_NAME"
cp "$ROOT/Resources/Info.plist" "$APP_DIR/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$APP_DIR/Contents/Info.plist"

# Ad-hoc signature so Gatekeeper lets the locally built app launch.
codesign --force --deep --sign - "$APP_DIR"

echo "Built $APP_DIR"
