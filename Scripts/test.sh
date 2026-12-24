#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

CLT="/Library/Developer/CommandLineTools"

export SWIFT_EXEC="$ROOT/Tools/swiftc"
export CLANG_MODULE_CACHE_PATH="$ROOT/.build/clang-cache"
export SWIFTPM_MODULECACHE_OVERRIDE="$ROOT/.build/clang-cache"
mkdir -p "$CLANG_MODULE_CACHE_PATH"

swift test \
    --disable-sandbox \
    --scratch-path "$ROOT/.build" \
    --cache-path "$ROOT/.build/spm-cache" \
    -Xswiftc -F -Xswiftc "$CLT/Library/Developer/Frameworks" \
    -Xswiftc -plugin-path -Xswiftc "$CLT/usr/lib/swift/host/plugins/testing" \
    -Xlinker -rpath -Xlinker "$CLT/Library/Developer/Frameworks" \
    -Xlinker -rpath -Xlinker "$CLT/Library/Developer/usr/lib" \
    "$@"
