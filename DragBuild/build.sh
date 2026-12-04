#!/usr/bin/env bash
# Builds DragBuild's native bridge (dlls/main.dll) on Linux and, with "package", the mod zip.
#   ./build.sh            tests, then the bridge only: build/main.dll
#   ./build.sh package    tests, the bridge, then ~/Downloads/Mods/Dune/DragBuild.zip (without tests and research)
# The bridge is StorageSorter's (StorageSorter/native/bridge.cpp), built with BRIDGE_ALLOWED_MODS = L"DragBuild": its
# functions go into DragBuild's Lua state only. Toolchain and checks as in StorageSorter/build.sh (clang-cl,
# llvm-dlltool-21, objdump, zip, rust-lld, the xwin splat in ../.xwin, Proton Wine for the guards' proof).
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
ss="$here/../StorageSorter"
XWIN="${XWIN:-$here/../.xwin}"
UE4SS_DLL="${UE4SS_DLL:-$HOME/Downloads/Mods/Dune/Dune Launcher/Runtime/ue4ss/UE4SS.dll}"
LLD="${LLD:-$(ls ~/.rustup/toolchains/*/lib/rustlib/x86_64-unknown-linux-gnu/bin/rust-lld 2>/dev/null | head -1)}"
WINE="${WINE:-$HOME/.local/share/Steam/compatibilitytools.d/GE-Proton-latest/files/bin/wine}"
out="$here/build"
mkdir -p "$out"

[[ -d "$XWIN/crt" ]] || { echo "no xwin splat at $XWIN (set XWIN)"; exit 1; }
[[ -f "$UE4SS_DLL" ]] || { echo "UE4SS.dll not found at $UE4SS_DLL (set UE4SS_DLL)"; exit 1; }
[[ -x "$LLD" ]] || { echo "rust-lld not found (set LLD)"; exit 1; }

# The Lua first: tests, syntax, and the native wrapper still StorageSorter's.
(cd "$here/.." && lua5.4 DragBuild/tests/plan_test.lua && lua5.4 DragBuild/tests/main_test.lua)
for f in "$here"/Scripts/*.lua; do luac5.4 -p "$f"; done
cmp -s "$ss/Scripts/native.lua" "$here/Scripts/native.lua" || { echo "Scripts/native.lua differs from StorageSorter's"; exit 1; }
cmp -s "$here/../shared/mod_settings_link.lua" "$here/Scripts/mod_settings_link.lua" \
  || { echo "Scripts/mod_settings_link.lua differs from shared/"; exit 1; }

# Import library for UE4SS.dll, from its export table (UE4SS publishes no .lib for this build).
{ echo "LIBRARY UE4SS.dll"; echo "EXPORTS"
  objdump -p "$UE4SS_DLL" | awk '/\[Ordinal\/Name Pointer\] Table/ {on=1; next} on && /^\s*\[/ {print $NF; next} on && NF==0 {on=0}'
} > "$out/UE4SS.def"
llvm-dlltool-21 -m i386:x86-64 -d "$out/UE4SS.def" -l "$out/UE4SS.lib"

CFLAGS=(--target=x86_64-pc-windows-msvc /std:c++20 /O2 /MD /EHsc /W3 -D_CRT_SECURE_NO_WARNINGS
  /imsvc "$XWIN/crt/include" /imsvc "$XWIN/sdk/include/ucrt" /imsvc "$XWIN/sdk/include/um" /imsvc "$XWIN/sdk/include/shared")
clang-cl "${CFLAGS[@]}" '-DBRIDGE_ALLOWED_MODS=L"DragBuild"' '-DBRIDGE_MOD_NAME=L"DragBuild"' \
  '-DBRIDGE_MOD_DESCRIPTION=L"Native helper for Drag Build: calls a game function its Lua cannot."' \
  /c "$ss/native/bridge.cpp" /Fo:"$out/bridge.obj"
"$LLD" -flavor link /dll /out:"$out/main.dll" "$out/bridge.obj" "$out/UE4SS.lib" \
  /libpath:"$XWIN/crt/lib/x86_64" /libpath:"$XWIN/sdk/lib/um/x86_64" /libpath:"$XWIN/sdk/lib/ucrt/x86_64" kernel32.lib

# Every UE4SS function the bridge imports must be in this UE4SS.dll's export table.
objdump -p "$out/main.dll" | grep -E 'start_mod|uninstall_mod' >/dev/null || { echo "exports missing"; exit 1; }
missing=0
while read -r name; do
  grep -qxF "$name" "$out/UE4SS.def" || { echo "not exported by UE4SS.dll: $name"; missing=1; }
done < <(objdump -p "$out/main.dll" | awk '/DLL Name: UE4SS.dll/ {on=1; next} on && /DLL Name:/ {on=0} on && $NF ~ /^\?/ {print $NF}')
(( missing == 0 )) || exit 1
# The allowlist really is DragBuild's (UTF-16 in the DLL), and not StorageSorter's.
python3 - "$out/main.dll" <<'P'
import sys
data = open(sys.argv[1], 'rb').read()
assert 'DragBuild'.encode('utf-16-le') in data, 'DragBuild not in the allowlist'
assert 'StorageSorter'.encode('utf-16-le') not in data, "StorageSorter's allowlist or name was built"
assert 'DevBridge'.encode('utf-16-le') not in data, 'DevBridge is in the allowlist'
P
echo "built $out/main.dll ($(objdump -p "$out/main.dll" | awk '/DLL Name: UE4SS.dll/ {on=1; next} on && /DLL Name:/ {on=0} on && $NF ~ /^\?/ {n++} END {print n}') UE4SS imports, all exported; allowlist DragBuild)"

# The memory guards' offline proof (StorageSorter/native/guarded_test.cpp), under the game's Proton Wine in a
# throwaway prefix: it must pass before a bridge goes to the game.
clang-cl "${CFLAGS[@]}" /c "$ss/native/guarded_test.cpp" /Fo:"$out/guarded_test.obj"
"$LLD" -flavor link /subsystem:console /out:"$out/guarded_test.exe" "$out/guarded_test.obj" \
  /libpath:"$XWIN/crt/lib/x86_64" /libpath:"$XWIN/sdk/lib/um/x86_64" /libpath:"$XWIN/sdk/lib/ucrt/x86_64" \
  kernel32.lib msvcrt.lib vcruntime.lib ucrt.lib
if [[ -x "$WINE" ]]; then
  prefix="$out/wineprefix"; mkdir -p "$prefix"
  WINEPREFIX="$prefix" WINEDEBUG=-all WINEDLLOVERRIDES="mscoree,mshtml=" "$WINE" "$out/guarded_test.exe" | tr -d '\r' \
    || { echo "guarded_test FAILED under Wine: not packaging"; exit 1; }
else
  echo "no Proton Wine at $WINE (set WINE): guarded_test not run"; [[ "${1:-}" == package ]] && exit 1
fi

if [[ "${1:-}" == package ]]; then
  stage="$out/stage"; rm -rf "$stage"; mkdir -p "$stage/DragBuild/dlls" "$stage/DragBuild/native"
  for part in mod.json mod.ini README.md Scripts; do cp -r "$here/$part" "$stage/DragBuild/"; done
  cp "$out/main.dll" "$stage/DragBuild/dlls/main.dll"
  cp "$ss/native/bridge.cpp" "$ss/native/guarded.hpp" "$ss/native/ue4ss_abi.hpp" "$stage/DragBuild/native/"
  zip_path="$HOME/Downloads/Mods/Dune/DragBuild.zip"
  rm -f "$zip_path"; (cd "$stage" && zip -qr "$zip_path" DragBuild)
  echo "packaged $zip_path ($(grep -oE '"version"\s*:\s*"[^"]+"' "$here/mod.json" | grep -oE '[0-9][^"]*'))"
fi
