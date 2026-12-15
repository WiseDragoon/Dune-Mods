#!/usr/bin/env bash
# Zips a staged mod for release: tools/zip_mod.sh <stage> <Id>, where <stage>/<Id> holds the mod's runtime files.
# Adds the repository's LICENSE to the mod folder, then writes <Name>-<version>.zip (the mod.json name without spaces,
# e.g. BetterBuilding-1.0.0.zip) to $PACKAGE_DIR (~/Downloads/Mods/Dune unless set) and prints its path. ZIP_SUFFIX (e.g. -debug) is added to the zip's
# name only, never to the version in mod.json.
set -euo pipefail
stage="$1"; id="$2"
repo="$(cd "$(dirname "$0")/.." && pwd)"
out="${PACKAGE_DIR:-$HOME/Downloads/Mods/Dune}"
manifest="$stage/$id/mod.json"
[ -f "$manifest" ] || { echo "zip_mod: no $manifest" >&2; exit 1; }
read -r name version < <(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d["name"].replace(" ",""), d["version"])' "$manifest")
cp "$repo/LICENSE" "$stage/$id/LICENSE"
mkdir -p "$out"
zip_path="$out/$name-$version${ZIP_SUFFIX:-}.zip"
rm -f "$zip_path"
(cd "$stage" && zip -qr "$zip_path" "$id")
echo "packaged $zip_path"
