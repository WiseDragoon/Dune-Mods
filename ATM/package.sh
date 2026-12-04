#!/usr/bin/env bash
# Packages the ATM: runs the tests, then writes ~/Downloads/Mods/Dune/ATM.zip (the mod without its tests and research).
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
(cd "$here/.." && for t in ATM/tests/*_test.lua; do lua5.4 "$t"; done)
for f in "$here"/Scripts/*.lua; do luac5.4 -p "$f"; done
stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
mkdir -p "$stage/ATM"
cp -r "$here/mod.json" "$here/README.md" "$here/WiseCore" "$here/Scripts" "$here/Icons" "$stage/ATM/"
zip_path="${ATM_ZIP:-$HOME/Downloads/Mods/Dune/ATM.zip}"
rm -f "$zip_path"
(cd "$stage" && zip -qr "$zip_path" ATM)
echo "packaged $zip_path"
