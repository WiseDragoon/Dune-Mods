#!/usr/bin/env bash
# The DEBUG build of a Lua mod: the normal package (tools/package.sh, tests included) plus Scripts/trail.lua (tools/trail.lua, the one copy) and the steps for
# the user from <Id>/debug/README-debug.md appended to the README, and no "nexus" block (a launcher update check must not offer the Nexus release over a debug
# build). The version in mod.json stays the release's (a "-debug" version sorts below the release and fails the launcher's version checks, 2026-12-13): only the
# zip is named <Name>-<version>-debug.zip. The mod's own main.lua loads Scripts/trail.lua when it is there (see Portals/Scripts/main.lua).
# Writes it to $PACKAGE_DIR (default ~/Downloads/Mods/Dune/dev: a debug build is never a release).
#   bash tools/build_debug.sh <Id>           the crash trail (every call into the game, written before it runs); steps from <Id>/debug/README-debug.md
#   bash tools/build_debug.sh <Id> timing    the stutter hunt: every callback and every search for game objects is timed, the slow ones go to slow.txt (see trail.lua);
#                                            steps from <Id>/debug/README-timing.md. The mod's main.lua needs no code for it: the loader is put in front of the
#                                            staged Scripts/main.lua here (one copy), so any mod can be timed.
# A mod that packages itself (it has its own build.sh: a native part that is not rebuilt here) is taken from its release zip, $BASE_ZIP or
# ~/Downloads/Mods/Dune/<Name>-<version>.zip, which must hold the very Lua files of the repository (it is refused when they differ).
set -euo pipefail
id="${1:?usage: tools/build_debug.sh <Id> [timing]}"
mode="${2:-trail}"
repo="$(cd "$(dirname "$0")/.." && pwd)"
out="${PACKAGE_DIR:-$HOME/Downloads/Mods/Dune/dev}"
case "$mode" in
    trail) readme="$repo/$id/debug/README-debug.md" ;;
    timing) readme="$repo/$id/debug/README-timing.md" ;;
    *) echo "unknown mode $mode (trail or timing)" >&2; exit 1 ;;
esac
[ -f "$readme" ] || { echo "no $readme" >&2; exit 1; }
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
luac5.4 -p "$repo/tools/trail.lua"
lua5.4 "$repo/tools/trail_test.lua" > /dev/null
mkdir -p "$tmp/stage"
if [ -f "$repo/$id/build.sh" ] || [ -f "$repo/$id/package.sh" ]; then
    zip="${BASE_ZIP:-$HOME/Downloads/Mods/Dune/$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d["name"].replace(" ", "") + "-" + d["version"])' "$repo/$id/mod.json").zip}"
    [ -f "$zip" ] || { echo "$id packages itself and its release zip is missing: $zip (build it first, or set BASE_ZIP)" >&2; exit 1; }
    unzip -q "$zip" -d "$tmp/stage"
    for f in "$repo/$id"/Scripts/*.lua; do
        cmp -s "$f" "$tmp/stage/$id/Scripts/$(basename "$f")" || { echo "$zip is not this source: Scripts/$(basename "$f") differs" >&2; exit 1; }
    done
else
    (cd "$repo" && PACKAGE_DIR="$tmp/plain" bash tools/package.sh "$id" > /dev/null)
    unzip -q "$tmp/plain"/*.zip -d "$tmp/stage"
fi
cp "$repo/tools/trail.lua" "$tmp/stage/$id/Scripts/trail.lua"
if [ "$mode" = timing ]; then
    # the loader goes in front of the staged main.lua (the repository's main.lua is not touched): it runs before the mod registers anything
    cat - "$tmp/stage/$id/Scripts/main.lua" > "$tmp/main.lua" <<'LUA'
-- DEBUG build (tools/build_debug.sh timing puts this block here; the repository's main.lua and the release zip do not have it): Scripts/trail.lua times every callback
-- this mod hands to the game and every search for game objects, and writes the slow ones to slow.txt in this folder. It changes nothing in the game.
do
    local root = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/Scripts/[^/]+$')
    local ok, err = pcall(function() dofile(root .. '/Scripts/trail.lua')({ dir = root, slow = 3, trail = false }) end)
    print('[DEBUG build] ' .. (ok and ('callbacks and searches of 3 ms or more are written to ' .. root .. '/slow.txt') or ('trail.lua failed: ' .. tostring(err))) .. '\n')
end
LUA
    luac5.4 -p "$tmp/main.lua"
    cp "$tmp/main.lua" "$tmp/stage/$id/Scripts/main.lua"
fi
{ echo; echo; cat "$readme"; } >> "$tmp/stage/$id/README.md"
python3 - "$tmp/stage/$id/mod.json" "$mode" <<'PY'
import json, sys
path, mode = sys.argv[1], sys.argv[2]
d = json.load(open(path))
d.pop("nexus", None)
if mode == "timing":
    what = ("DEBUG BUILD, for troubleshooting stutter only: " + d["name"] + " as it stands now, plus a timer (trail.lua writes slow.txt in this folder) of every callback "
            "the mod hands to the game and every search for game objects that takes 3 ms or more. The timer changes nothing in the game. ")
else:
    what = ("DEBUG BUILD, for troubleshooting a crash only: the same " + d["name"] + ", plus a trail (trail.lua writes trail_a.txt and trail_b.txt in this folder) of every call "
            "the mod makes into the game. It changes nothing in the game. ")
d["description"] = what + d["description"]
json.dump(d, open(path, "w"), indent=2)
PY
(cd "$repo" && PACKAGE_DIR="$out" ZIP_SUFFIX=-debug tools/zip_mod.sh "$tmp/stage" "$id")
