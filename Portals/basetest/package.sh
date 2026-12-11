#!/usr/bin/env bash
# Packages the Portals base test: syntax-checks it and the pieces, then writes ~/Downloads/Mods/Dune/PortalsBaseTest-<version>.zip.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
for f in "$here"/Scripts/*.lua "$here"/WiseCore/pieces.lua; do luac5.4 -p "$f"; done
# WiseCore's own loader and check, on this mod's file (the game rejected an earlier version that used a global like pairs)
(cd "$here/../.." && lua5.4 -e '
    local P = dofile("WiseCore/Scripts/pieces.lua")
    local list, err = P.loadFile("Portals/basetest/WiseCore/pieces.lua", function(path)
        local f = io.open(path) if not f then return nil end
        local t = f:read("a") f:close() return t
    end)
    assert(list, err)
    for _, p in ipairs(list) do
        local bad = P.check(p)
        assert(#bad == 0, p.row .. ": " .. table.concat(bad, "; "))
    end
    print(#list .. " pieces load with no globals and pass the WiseCore check")')
stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
mkdir -p "$stage/PortalsBaseTest"
cp -r "$here/mod.json" "$here/WiseCore" "$here/Scripts" "$stage/PortalsBaseTest/"
"$here/../../tools/zip_mod.sh" "$stage" PortalsBaseTest
