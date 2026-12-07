#!/usr/bin/env bash
# Builds the Storage Sorter's native bridge (dlls/main.dll, Windows x64) on Linux and, with "package", the mod zip.
#   ./build.sh            the bridge only: build/main.dll
#   ./build.sh package    the bridge, then ~/Downloads/Mods/Dune/<Name>-<version>.zip (the whole mod, without tests)
# Same toolchain as ConsoleHookDeferral (see its README "Toolchain"): clang-cl, llvm-dlltool-21, objdump, zip,
# rust-lld from a Rust toolchain, and the MSVC CRT + Windows SDK splatted by xwin in ../.xwin.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
XWIN="${XWIN:-$here/../.xwin}"
UE4SS_DLL="${UE4SS_DLL:-$HOME/Downloads/Mods/Dune/Dune Launcher/Runtime/ue4ss/UE4SS.dll}"
LLD="${LLD:-$(ls ~/.rustup/toolchains/*/lib/rustlib/x86_64-unknown-linux-gnu/bin/rust-lld 2>/dev/null | head -1)}"
out="$here/build"
mkdir -p "$out"

[[ -d "$XWIN/crt" ]] || { echo "no xwin splat at $XWIN (set XWIN)"; exit 1; }
[[ -f "$UE4SS_DLL" ]] || { echo "UE4SS.dll not found at $UE4SS_DLL (set UE4SS_DLL)"; exit 1; }
[[ -x "$LLD" ]] || { echo "rust-lld not found (set LLD)"; exit 1; }

# Import library for UE4SS.dll, from its export table (UE4SS publishes no .lib for this build).
{ echo "LIBRARY UE4SS.dll"; echo "EXPORTS"
  objdump -p "$UE4SS_DLL" | awk '/\[Ordinal\/Name Pointer\] Table/ {on=1; next} on && /^\s*\[/ {print $NF; next} on && NF==0 {on=0}'
} > "$out/UE4SS.def"
llvm-dlltool-21 -m i386:x86-64 -d "$out/UE4SS.def" -l "$out/UE4SS.lib"

clang-cl --target=x86_64-pc-windows-msvc /std:c++20 /O2 /MD /EHsc /W3 -D_CRT_SECURE_NO_WARNINGS \
  /imsvc "$XWIN/crt/include" /imsvc "$XWIN/sdk/include/ucrt" /imsvc "$XWIN/sdk/include/um" /imsvc "$XWIN/sdk/include/shared" \
  /c "$here/native/bridge.cpp" /Fo:"$out/bridge.obj"
"$LLD" -flavor link /dll /out:"$out/main.dll" "$out/bridge.obj" "$out/UE4SS.lib" \
  /libpath:"$XWIN/crt/lib/x86_64" /libpath:"$XWIN/sdk/lib/um/x86_64" /libpath:"$XWIN/sdk/lib/ucrt/x86_64" kernel32.lib

# Every UE4SS function the bridge imports must be in this UE4SS.dll's export table.
objdump -p "$out/main.dll" | grep -E 'start_mod|uninstall_mod' >/dev/null || { echo "exports missing"; exit 1; }
missing=0
while read -r name; do
  grep -qxF "$name" "$out/UE4SS.def" || { echo "not exported by UE4SS.dll: $name"; missing=1; }
done < <(objdump -p "$out/main.dll" | awk '/DLL Name: UE4SS.dll/ {on=1; next} on && /DLL Name:/ {on=0} on && $NF ~ /^\?/ {print $NF}')
(( missing == 0 )) || exit 1
echo "built $out/main.dll ($(objdump -p "$out/main.dll" | awk '/DLL Name: UE4SS.dll/ {on=1; next} on && /DLL Name:/ {on=0} on && $NF ~ /^\?/ {n++} END {print n}') UE4SS imports, all exported)"

# The memory guards' offline proof (native/guarded_test.cpp), run under the game's Proton Wine in a throwaway
# prefix. It must pass before the bridge goes to the game: a guard that let a fault through killed the game once.
WINE="${WINE:-$HOME/.local/share/Steam/compatibilitytools.d/GE-Proton-latest/files/bin/wine}"
clang-cl --target=x86_64-pc-windows-msvc /std:c++20 /O2 /MD /EHsc /W3 -D_CRT_SECURE_NO_WARNINGS \
  /imsvc "$XWIN/crt/include" /imsvc "$XWIN/sdk/include/ucrt" /imsvc "$XWIN/sdk/include/um" /imsvc "$XWIN/sdk/include/shared" \
  /c "$here/native/guarded_test.cpp" /Fo:"$out/guarded_test.obj"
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
  stage="$out/stage"; rm -rf "$stage"; mkdir -p "$stage/StorageSorter/dlls"
  for part in mod.json mod.ini README.md Scripts WiseCore Icons; do
    [[ -e "$here/$part" ]] && cp -r "$here/$part" "$stage/StorageSorter/"
  done
  cp "$out/main.dll" "$stage/StorageSorter/dlls/main.dll"
  # the settings as this version ships them: mod.ini is rebuilt from it at start (Scripts/settings_upgrade.lua), since
  # launchers keep the user's mod.ini on updates
  cp "$here/mod.ini" "$stage/StorageSorter/mod.ini.default"
  mkdir -p "$stage/StorageSorter/native" && cp "$here/native/"*.cpp "$here/native/"*.hpp "$stage/StorageSorter/native/"
  "$here/../tools/zip_mod.sh" "$stage" StorageSorter
fi
