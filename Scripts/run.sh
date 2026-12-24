#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"

"$ROOT/Scripts/bundle.sh" "${1:-release}"
open "$ROOT/build/Teleprompter.app"
