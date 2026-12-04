#!/usr/bin/env bash
# Runs a Lua chunk in the running game through the DevBridge mod and prints the result.
#   tools/bridge.sh probe.lua          run a file
#   tools/bridge.sh -e 'print(1+1)'    run an expression or statements
# The game must be in a world (or at least past start-up) with DevBridge enabled.
set -euo pipefail
DIR="${DEVBRIDGE_DIR:-$HOME/Downloads/Mods/Dune/Dune Launcher/Mods/DevBridge/bridge}"
TIMEOUT_S="${BRIDGE_TIMEOUT:-30}"

[[ -d "$DIR" ]] || { echo "bridge: $DIR not found (is DevBridge installed?)" >&2; exit 2; }
if [[ "${1:-}" == "-e" ]]; then src="${2:?usage: bridge.sh -e CODE}"; else src="$(cat "${1:?usage: bridge.sh FILE | -e CODE}")"; fi

rm -f "$DIR/out.txt"
printf '%s\n' "$src" > "$DIR/in.lua.tmp"
mv -f "$DIR/in.lua.tmp" "$DIR/in.lua"   # atomic: the bridge never sees a half-written chunk

deadline=$(( $(date +%s) + TIMEOUT_S ))
until [[ -f "$DIR/out.txt" ]]; do
    if (( $(date +%s) >= deadline )); then
        rm -f "$DIR/in.lua"
        echo "bridge: no answer in ${TIMEOUT_S}s (game not running, DevBridge disabled, or the chunk is still running)" >&2
        exit 1
    fi
    sleep 0.1
done
cat "$DIR/out.txt"
