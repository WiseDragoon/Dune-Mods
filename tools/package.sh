#!/usr/bin/env bash
# Packages Lua mods for the launcher: tools/package.sh <Id> [<Id>...] runs each mod's tests and the shared-file test,
# syntax-checks its scripts, then writes ~/Downloads/Mods/Dune/<Id>.zip with the mod's runtime parts only (mod.json,
# mod.ini, README.md, Scripts, WiseCore, NBS, Icons, dlls, and native sources when present; no tests, no research).
# ATM and BloodTanks keep their own package.sh.
set -euo pipefail
repo="$(cd "$(dirname "$0")/.." && pwd)"
out="${PACKAGE_DIR:-$HOME/Downloads/Mods/Dune}"
cd "$repo"
lua5.4 tools/mod_settings_link_test.lua
for id in "$@"; do
    [ -f "$id/mod.json" ] || { echo "no mod $id" >&2; exit 1; }
    # mods with a native part build and package themselves (their DLL is not kept in the repository)
    if [ -f "$id/build.sh" ] || [ -f "$id/package.sh" ]; then
        echo "$id packages itself: run $id/build.sh package (or $id/package.sh)" >&2; exit 1
    fi
    for t in "$id"/tests/*_test.lua; do [ -e "$t" ] && lua5.4 "$t" > /dev/null; done
    for f in "$id"/Scripts/*.lua; do luac5.4 -p "$f"; done
    if [ -f "$id/Scripts/mod_settings_link.lua" ]; then
        cmp -s shared/mod_settings_link.lua "$id/Scripts/mod_settings_link.lua" || { echo "$id: stale mod_settings_link.lua" >&2; exit 1; }
    fi
    stage="$(mktemp -d)"
    mkdir -p "$stage/$id"
    for part in mod.json mod.ini README.md Scripts WiseCore NBS Icons dlls native; do
        [ -e "$id/$part" ] && cp -r "$id/$part" "$stage/$id/"
    done
    rm -f "$out/$id.zip"
    (cd "$stage" && zip -qr "$out/$id.zip" "$id")
    rm -rf "$stage"
    echo "packaged $out/$id.zip ($(grep -oE '"version"\s*:\s*"[^"]+"' "$id/mod.json" | grep -oE '[0-9][^"]*'))"
done
