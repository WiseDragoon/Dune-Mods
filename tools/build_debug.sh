#!/usr/bin/env bash
# The DEBUG build of a Lua mod: the normal package (tools/package.sh, tests included) plus Scripts/trail.lua (tools/trail.lua, the one copy) and the steps for
# the user from <Id>/debug/README-debug.md appended to the README; version "<version>-debug", and no "nexus" block (a launcher update check must not offer the
# Nexus release over a debug build: "1.0.0-debug" sorts below "1.0.0"). The mod's own main.lua loads Scripts/trail.lua when it is there (see Portals/Scripts/main.lua).
# Writes <Name>-<version>-debug.zip to $PACKAGE_DIR (default ~/Downloads/Mods/Dune/dev: a debug build is never a release).
#   bash tools/build_debug.sh <Id>
set -euo pipefail
id="${1:?usage: tools/build_debug.sh <Id>}"
repo="$(cd "$(dirname "$0")/.." && pwd)"
out="${PACKAGE_DIR:-$HOME/Downloads/Mods/Dune/dev}"
[ -f "$repo/$id/debug/README-debug.md" ] || { echo "no $id/debug/README-debug.md" >&2; exit 1; }
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
luac5.4 -p "$repo/tools/trail.lua"
lua5.4 "$repo/tools/trail_test.lua" > /dev/null
(cd "$repo" && PACKAGE_DIR="$tmp/plain" bash tools/package.sh "$id" > /dev/null)
mkdir -p "$tmp/stage"
unzip -q "$tmp/plain"/*.zip -d "$tmp/stage"
cp "$repo/tools/trail.lua" "$tmp/stage/$id/Scripts/trail.lua"
{ echo; echo; cat "$repo/$id/debug/README-debug.md"; } >> "$tmp/stage/$id/README.md"
python3 - "$tmp/stage/$id/mod.json" <<'PY'
import json, sys
path = sys.argv[1]
d = json.load(open(path))
d["version"] += "-debug"
d.pop("nexus", None)
d["description"] = ("DEBUG BUILD, for troubleshooting a crash only: the same " + d["name"] + ", plus a trail (trail.lua writes trail_a.txt and trail_b.txt in this folder) of every call "
                    "the mod makes into the game. It changes nothing in the game. " + d["description"])
json.dump(d, open(path, "w"), indent=2)
PY
(cd "$repo" && PACKAGE_DIR="$out" tools/zip_mod.sh "$tmp/stage" "$id")
