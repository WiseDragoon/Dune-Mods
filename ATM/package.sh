#!/usr/bin/env bash
# Packages the ATM: runs the tests, then writes ~/Downloads/Mods/Dune/ATM-<version>.zip (the mod without its
# tests and research, with the LICENSE; tools/zip_mod.sh).
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
(cd "$here/.." && for t in ATM/tests/*_test.lua; do lua5.4 "$t"; done)
for f in "$here"/Scripts/*.lua; do luac5.4 -p "$f"; done
stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
mkdir -p "$stage/ATM"
cp -r "$here/mod.json" "$here/README.md" "$here/WiseCore" "$here/Scripts" "$here/Icons" "$stage/ATM/"
"$here/../tools/zip_mod.sh" "$stage" ATM
