#!/usr/bin/env bash
# wine_run.sh <wine> <exe>: runs a Windows test program in the one Wine prefix all builds share. Wine fills a new
# prefix with about 635 MB, so it lives outside the repo instead of in each mod's build/.
set -euo pipefail
prefix="${XDG_CACHE_HOME:-$HOME/.cache}/dune-mods/wineprefix"
mkdir -p "$prefix"
WINEPREFIX="$prefix" WINEDEBUG=-all WINEDLLOVERRIDES="mscoree,mshtml=" exec "$1" "$2"
