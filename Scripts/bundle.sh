#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

CONFIG="${1:-debug}"

export SWIFT_EXEC="$ROOT/Tools/swiftc"
export CLANG_MODULE_CACHE_PATH="$ROOT/.build/clang-cache"
export SWIFTPM_MODULECACHE_OVERRIDE="$ROOT/.build/clang-cache"
mkdir -p "$CLANG_MODULE_CACHE_PATH"

swift build \
    --disable-sandbox \
    --scratch-path "$ROOT/.build" \
    --cache-path "$ROOT/.build/spm-cache" \
    -c "$CONFIG" \
    --product TeleprompterApp

BIN_DIR="$(swift build \
    --disable-sandbox \
    --scratch-path "$ROOT/.build" \
    --cache-path "$ROOT/.build/spm-cache" \
    -c "$CONFIG" \
    --show-bin-path)"

APP="$ROOT/build/Teleprompter.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

cp "$BIN_DIR/TeleprompterApp" "$APP/Contents/MacOS/Teleprompter"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"

if [ -f "$ROOT/Resources/AppIcon.icns" ]; then
    cp "$ROOT/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
fi

# Copy any SwiftPM resource bundles produced next to the binary.
for bundle in "$BIN_DIR"/*.bundle; do
    [ -e "$bundle" ] || continue
    cp -R "$bundle" "$APP/Contents/Resources/"
done

codesign --force --sign - "$APP"

echo "ساخته شد: $APP"
