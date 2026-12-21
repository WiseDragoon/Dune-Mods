#!/usr/bin/env bash
# trial.sh name yaw start press keys secs: one run at an obstacle (probe18_trial.lua; set S.origin first), the frame
# log kept as trials/<name>.txt and summed up. Example: trial.sh railing_jump 260 0 300 jump 2.0
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
bridge="$here/../../tools/bridge.sh"
dir="${DEVBRIDGE_DIR:-$HOME/Downloads/Mods/Dune/Dune Launcher/Mods/DevBridge/bridge}"
rm -f "$dir/trial.txt"
"$bridge" -e "S.trial = { yaw = $2, start = $3, press = $4, keys = '$5', secs = $6 } return 'set'" >/dev/null
"$bridge" "$here/probe18_trial.lua" >/dev/null
for _ in $(seq 1 100); do sleep 0.3; grep -q '^end ' "$dir/trial.txt" 2>/dev/null && break; done
mkdir -p "$here/trials"
cp "$dir/trial.txt" "$here/trials/$1.txt"
python3 -I "$here/summarize_trial.py" "$1" "$here/trials/$1.txt"
