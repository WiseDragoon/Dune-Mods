#!/usr/bin/env bash
# Development aid (WiseCore preview debugging, with the user's permission): captures the screen, keeps only a crop of
# the main game monitor (5120x1440 at the top left; other monitors are never saved), writes .shots/<name>.png.
#   tools/shot.sh name [x y w h]     (crop in the monitor's pixels; default: the middle third, where previews stand)
set -euo pipefail
dir="$(cd "$(dirname "$0")/.." && pwd)/.shots"
mkdir -p "$dir"
name="${1:-shot}"; x="${2:-1700}"; y="${3:-100}"; w="${4:-1700}"; h="${5:-1100}"
timeout 20 spectacle -b -n -f -o "$dir/.full.png" >/dev/null 2>&1
python3 - "$dir/.full.png" "$dir/$name.png" "$x" "$y" "$w" "$h" <<'P'
import sys
from PIL import Image
src, dst, x, y, w, h = sys.argv[1], sys.argv[2], *map(int, sys.argv[3:])
im = Image.open(src).crop((0, 0, 5120, 1440))  # the main monitor only
im.crop((x, y, x + w, y + h)).save(dst)
print(dst)
P
rm -f "$dir/.full.png"
