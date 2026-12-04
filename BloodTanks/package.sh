#!/usr/bin/env bash
# Packages Blood Tanks: runs the tests, then writes ~/Downloads/Mods/Dune/BloodTanks.zip (the mod without its tests).
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
(cd "$here/.." && lua5.4 BloodTanks/tests/blood_test.lua)
stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
mkdir -p "$stage/BloodTanks"
cp -r "$here/mod.json" "$here/README.md" "$here/WiseCore" "$here/Scripts" "$here/Icons" "$stage/BloodTanks/"
zip_path="$HOME/Downloads/Mods/Dune/BloodTanks.zip"
rm -f "$zip_path"
(cd "$stage" && zip -qr "$zip_path" BloodTanks)
echo "packaged $zip_path"
