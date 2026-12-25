#!/usr/bin/env bash
# Packages Lua mods for the launcher: tools/package.sh <Id> [<Id>...] runs each mod's tests and the shared-file test,
# syntax-checks its scripts, builds its animation files when it has any (<Id>/anim/build.py), then writes ~/Downloads/Mods/Dune/<Name>-<version>.zip (tools/zip_mod.sh) with the mod's
# runtime parts only (mod.json, mod.ini, README.md, Scripts, Paks, WiseCore, NBS, Icons, dlls, and native sources when
# present; no tests, no research) and the LICENSE.
# ATM and BloodTanks keep their own package.sh.
set -euo pipefail
repo="$(cd "$(dirname "$0")/.." && pwd)"
out="${PACKAGE_DIR:-$HOME/Downloads/Mods/Dune}"
cd "$repo"
lua5.4 tools/mod_settings_link_test.lua
lua5.4 tools/prompt_title_test.lua
lua5.4 tools/native_test.lua
lua5.4 tools/ghost_test.lua
lua5.4 tools/window_test.lua
for id in "$@"; do
    [ -f "$id/mod.json" ] || { echo "no mod $id" >&2; exit 1; }
    # mods with a native part build and package themselves (their DLL is not kept in the repository)
    if [ -f "$id/build.sh" ] || [ -f "$id/package.sh" ]; then
        echo "$id packages itself: run $id/build.sh package (or $id/package.sh)" >&2; exit 1
    fi
    for t in "$id"/tests/*_test.lua; do [ -e "$t" ] && lua5.4 "$t" > /dev/null; done
    for f in "$id"/Scripts/*.lua; do luac5.4 -p "$f"; done
    # the shared files a mod ships (Mod Settings link, settings upgrade, building grid...) are the canonical copies
    for shared in shared/*.lua; do
        name="$(basename "$shared")"
        if [ -f "$id/Scripts/$name" ]; then
            cmp -s "$shared" "$id/Scripts/$name" || { echo "$id: stale $name (copy shared/$name over it)" >&2; exit 1; }
        fi
    done
    if [ -f "$id/anim/build.py" ]; then python3 "$id/anim/build.py"; fi
    stage="$(mktemp -d)"
    mkdir -p "$stage/$id"
    for part in mod.json mod.ini README.md Scripts Paks WiseCore NBS Icons dlls native; do
        [ -e "$id/$part" ] && cp -r "$id/$part" "$stage/$id/"
    done
    # the settings file again, untouched, for the settings upgrade (a launcher keeps the user's mod.ini on updates): a mod that ships
    # Scripts/settings_upgrade.lua, or reads WiseCore's copy (its scripts name settings_upgrade)
    if [ -f "$id/Scripts/settings_upgrade.lua" ] || grep -qs settings_upgrade "$id"/Scripts/*.lua; then cp "$id/mod.ini" "$stage/$id/mod.ini.default"; fi
    PACKAGE_DIR="$out" tools/zip_mod.sh "$stage" "$id"
    rm -rf "$stage"
done
