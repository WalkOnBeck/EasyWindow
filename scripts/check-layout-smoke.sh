#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SDK_PATH="${MACOS_SDK_PATH:-$(xcrun --sdk macosx --show-sdk-path)}"
OUTPUT="${TMPDIR:-/tmp}/easywindow-layout-smoke-$$"
MODULE_CACHE="${TMPDIR:-/tmp}/easywindow-layout-modules-$$"
trap 'rm -f "$OUTPUT"; rm -rf "$MODULE_CACHE"' EXIT
mkdir -p "$MODULE_CACHE"

cd "$ROOT"
swiftc \
    -sdk "$SDK_PATH" \
    -target arm64-apple-macosx15.0 \
    -module-cache-path "$MODULE_CACHE" \
    Sources/EasyWindow/Models.swift \
    Sources/EasyWindow/ExtensionContracts.swift \
    Sources/EasyWindow/LayoutEngine.swift \
    scripts/LayoutSmoke.swift \
    -framework AppKit \
    -framework ApplicationServices \
    -framework CoreGraphics \
    -o "$OUTPUT"
"$OUTPUT"
