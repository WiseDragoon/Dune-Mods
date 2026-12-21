#!/usr/bin/env bash
# Builds WiseCore's native core (dlls/main.dll, Windows x64) on Linux and, with "package", the mod zip.
#   ./build.sh            the core only: build/main.dll
#   ./build.sh package    the core, then ~/Downloads/Mods/Dune/<Name>-<version>.zip (the mod without tests and research)
#   ./build.sh debug      the same, plus debug/debug.lua as Scripts/debug.lua (placement diagnostics to debug.log, nothing
#                         changed in the game): ~/Downloads/Mods/Dune/WiseCore-<version>-debug.zip, for troubleshooting only
# Toolchain (as ConsoleHookDeferral and StorageSorter): clang-cl, llvm-dlltool-21, objdump, zip, rust-lld from a Rust
# toolchain, and the MSVC CRT + Windows SDK splatted by xwin in ../.xwin.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
XWIN="${XWIN:-$here/../.xwin}"
UE4SS_DLL="${UE4SS_DLL:-$HOME/Downloads/Mods/Dune/Dune Launcher/Runtime/ue4ss/UE4SS.dll}"
LLD="${LLD:-$(ls ~/.rustup/toolchains/*/lib/rustlib/x86_64-unknown-linux-gnu/bin/rust-lld 2>/dev/null | head -1)}"
WINE="${WINE:-$HOME/.local/share/Steam/compatibilitytools.d/GE-Proton-latest/files/bin/wine}"
out="$here/build"
mkdir -p "$out"

[[ -d "$XWIN/crt" ]] || { echo "no xwin splat at $XWIN (set XWIN)"; exit 1; }
[[ -f "$UE4SS_DLL" ]] || { echo "UE4SS.dll not found at $UE4SS_DLL (set UE4SS_DLL)"; exit 1; }
[[ -x "$LLD" ]] || { echo "rust-lld not found (set LLD)"; exit 1; }
CL=(clang-cl --target=x86_64-pc-windows-msvc /std:c++20 /O2 /MD /EHsc /W3 -D_CRT_SECURE_NO_WARNINGS
  /imsvc "$XWIN/crt/include" /imsvc "$XWIN/sdk/include/ucrt" /imsvc "$XWIN/sdk/include/um" /imsvc "$XWIN/sdk/include/shared")
LIBS=(/libpath:"$XWIN/crt/lib/x86_64" /libpath:"$XWIN/sdk/lib/um/x86_64" /libpath:"$XWIN/sdk/lib/ucrt/x86_64")

# Import library for UE4SS.dll, from its export table (UE4SS publishes no .lib for this build).
{ echo "LIBRARY UE4SS.dll"; echo "EXPORTS"
  objdump -p "$UE4SS_DLL" | awk '/\[Ordinal\/Name Pointer\] Table/ {on=1; next} on && /^\s*\[/ {print $NF; next} on && NF==0 {on=0}'
} > "$out/UE4SS.def"
llvm-dlltool-21 -m i386:x86-64 -d "$out/UE4SS.def" -l "$out/UE4SS.lib"

"${CL[@]}" /c "$here/native/core.cpp" /Fo:"$out/core.obj"
"$LLD" -flavor link /dll /out:"$out/main.dll" "$out/core.obj" "$out/UE4SS.lib" "${LIBS[@]}" kernel32.lib

# Every UE4SS function the core imports must be in this UE4SS.dll's export table.
objdump -p "$out/main.dll" | grep -E 'start_mod|uninstall_mod' >/dev/null || { echo "exports missing"; exit 1; }
missing=0
while read -r name; do
  grep -qxF "$name" "$out/UE4SS.def" || { echo "not exported by UE4SS.dll: $name"; missing=1; }
done < <(objdump -p "$out/main.dll" | awk '/DLL Name: UE4SS.dll/ {on=1; next} on && /DLL Name:/ {on=0} on && $NF ~ /^\?/ {print $NF}')
(( missing == 0 )) || exit 1
echo "built $out/main.dll"

# The memory guards' offline proof, under the game's Proton Wine in a throwaway prefix: it must pass before the core
# goes to the game (a guard that let a fault through killed the game once, see StorageSorter).
"${CL[@]}" /c "$here/native/guarded_test.cpp" /Fo:"$out/guarded_test.obj"
"$LLD" -flavor link /subsystem:console /out:"$out/guarded_test.exe" "$out/guarded_test.obj" "${LIBS[@]}" \
  kernel32.lib msvcrt.lib vcruntime.lib ucrt.lib
if [[ -x "$WINE" ]]; then
  prefix="$out/wineprefix"; mkdir -p "$prefix"
  WINEPREFIX="$prefix" WINEDEBUG=-all WINEDLLOVERRIDES="mscoree,mshtml=" "$WINE" "$out/guarded_test.exe" | tr -d '\r' | tail -1 \
    || { echo "guarded_test FAILED under Wine: not packaging"; exit 1; }
else
  echo "no Proton Wine at $WINE (set WINE): guarded_test not run"; [[ "${1:-}" == package || "${1:-}" == debug ]] && exit 1
fi

if [[ "${1:-}" == package || "${1:-}" == debug ]]; then
  for f in "$here"/Scripts/*.lua "$here"/debug/*.lua "$here"/../shared/*.lua; do luac5.4 -p "$f"; done
  (cd "$here/.." && for t in WiseCore/tests/*_test.lua tools/prompt_title_test.lua tools/native_test.lua tools/ghost_test.lua tools/floor_test.lua tools/building_grid_test.lua; do lua5.4 "$t"; done)
  stage="$out/stage"; rm -rf "$stage"; mkdir -p "$stage/WiseCore/dlls"
  for part in mod.json README.md Scripts Icons; do
    [[ -e "$here/$part" ]] && cp -r "$here/$part" "$stage/WiseCore/"
  done
  if [[ "${1:-}" == debug ]]; then
    # the debug build: the diagnostics file, the version "<version>-debug", and the steps for the user in the README
    cp "$here/debug/debug.lua" "$stage/WiseCore/Scripts/debug.lua"
    { echo; echo; cat "$here/debug/README-debug.md"; } >> "$stage/WiseCore/README.md"
    python3 - "$stage/WiseCore/mod.json" <<'PY'
import json, sys
path = sys.argv[1]
d = json.load(open(path))
d["version"] += "-debug"
d["description"] = ("DEBUG BUILD, for troubleshooting only: the same WiseCore, plus a log (debug.lua writes debug.log in this folder) "
                    "of why the build preview refuses a spot. It changes nothing in the game. " + d["description"])
json.dump(d, open(path, "w"), indent=2)
PY
  fi
  # the Lua files several mods share (the repository's shared/): a mod reads them from WiseCore/Scripts/shared instead of shipping a copy
  mkdir -p "$stage/WiseCore/Scripts/shared" && cp "$here/../shared/"*.lua "$stage/WiseCore/Scripts/shared/"
  cp "$out/main.dll" "$stage/WiseCore/dlls/main.dll"
  mkdir -p "$stage/WiseCore/native" && cp "$here/native/"*.cpp "$here/native/"*.hpp "$stage/WiseCore/native/"
  "$here/../tools/zip_mod.sh" "$stage" WiseCore
fi
