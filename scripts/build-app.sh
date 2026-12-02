#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CONFIGURATION="${1:-release}"
APP_PATH="$ROOT/.build/EasyWindow.app"
SDK_PATH="${MACOS_SDK_PATH:-$(xcrun --sdk macosx --show-sdk-path)}"
SWIFTPM_CACHE="${SWIFTPM_CACHE_PATH:-${TMPDIR:-/tmp}/easywindow-swift-cache}"
SWIFTPM_CONFIG="${SWIFTPM_CONFIG_PATH:-${TMPDIR:-/tmp}/easywindow-swift-config}"
SWIFTPM_SECURITY="${SWIFTPM_SECURITY_PATH:-${TMPDIR:-/tmp}/easywindow-swift-security}"

cd "$ROOT"
SCRATCH_PATH="$ROOT/.build/arm64"
swift build -c "$CONFIGURATION" \
    --triple arm64-apple-macosx15.0 \
    --sdk "$SDK_PATH" \
    --scratch-path "$SCRATCH_PATH" \
    --cache-path "$SWIFTPM_CACHE" \
    --config-path "$SWIFTPM_CONFIG" \
    --security-path "$SWIFTPM_SECURITY" \
    --manifest-cache local
BINARY="$SCRATCH_PATH/arm64-apple-macosx/$CONFIGURATION/EasyWindow"
test -f "$BINARY"
lipo "$BINARY" -verify_arch arm64

rm -rf "$APP_PATH"
mkdir -p "$APP_PATH/Contents/MacOS" "$APP_PATH/Contents/Resources"
cp "$ROOT/Info.plist" "$APP_PATH/Contents/Info.plist"
cp "$BINARY" "$APP_PATH/Contents/MacOS/EasyWindow"
printf 'APPL????' > "$APP_PATH/Contents/PkgInfo"
codesign --force --deep --sign - "$APP_PATH"
printf 'Built %s\n' "$APP_PATH"
