#!/usr/bin/env bash
# Renders every piece sprite (one Blender process each) + the manifest into Assets/Pieces.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
BLENDER="${BLENDER:-/Applications/Blender.app/Contents/MacOS/Blender}"
OUT="$ROOT/Assets/Pieces"
SAMPLES="${SAMPLES:-128}"
cd "$ROOT"
"$BLENDER" -b -P scripts/blender/render_pieces.py -- "$OUT" 1 manifest >/dev/null
for set in chrome holo; do
  for c in w b; do
    for k in p n b r q k; do
      "$BLENDER" -b -P scripts/blender/render_pieces.py -- "$OUT" "$SAMPLES" "$set/$c$k" 2>&1 | grep -E "^Rendered|Error" || true
    done
  done
done
