#!/usr/bin/env bash
# Packages Blood Tanks: runs the tests, then writes ~/Downloads/Mods/Dune/BloodTanks-<version>.zip (the mod without
# its tests, with the LICENSE; tools/zip_mod.sh).
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
(cd "$here/.." && lua5.4 BloodTanks/tests/blood_test.lua)
stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
mkdir -p "$stage/BloodTanks"
cp -r "$here/mod.json" "$here/README.md" "$here/WiseCore" "$here/Scripts" "$here/Icons" "$stage/BloodTanks/"
"$here/../tools/zip_mod.sh" "$stage" BloodTanks
