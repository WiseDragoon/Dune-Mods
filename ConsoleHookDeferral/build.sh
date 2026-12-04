#!/usr/bin/env bash
# Builds ConsoleHookDeferral (Windows x64 DLL) on Linux and packages build/ConsoleHookDeferral.zip.
#   ./build.sh          the mod
#   ./build.sh probe    the research probe (build/UE4SSHookProbe.zip), see README "Research probe"
# Needs: clang-cl (LLVM 21), llvm-dlltool-21, objdump, zip, a Rust toolchain (for rust-lld), and the MSVC CRT +
# Windows SDK splatted by xwin (see README "Toolchain").
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
XWIN="${XWIN:-$here/../.xwin}"
UE4SS_DLL="${UE4SS_DLL:-$HOME/Downloads/Mods/Dune/Dune Launcher/Runtime/ue4ss/UE4SS.dll}"
LLD="${LLD:-$(ls ~/.rustup/toolchains/*/lib/rustlib/x86_64-unknown-linux-gnu/bin/rust-lld 2>/dev/null | head -1)}"
target="${1:-mod}"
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

case "$target" in
  mod)   src="$here/src/defer.cpp";       name=ConsoleHookDeferral; manifest="$here/mod.json" ;;
  probe) src="$here/research/probe.cpp";  name=UE4SSHookProbe;      manifest="$here/research/probe.mod.json" ;;
  *) echo "usage: $0 [mod|probe]"; exit 2 ;;
esac

clang-cl --target=x86_64-pc-windows-msvc /std:c++20 /O2 /MD /EHsc /W3 -D_CRT_SECURE_NO_WARNINGS \
  /imsvc "$XWIN/crt/include" /imsvc "$XWIN/sdk/include/ucrt" /imsvc "$XWIN/sdk/include/um" /imsvc "$XWIN/sdk/include/shared" \
  /c "$src" /Fo:"$out/$name.obj"
"$LLD" -flavor link /dll /out:"$out/$name.dll" "$out/$name.obj" "$out/UE4SS.lib" \
  /libpath:"$XWIN/crt/lib/x86_64" /libpath:"$XWIN/sdk/lib/um/x86_64" /libpath:"$XWIN/sdk/lib/ucrt/x86_64" kernel32.lib

# Package: <name>/mod.json, <name>/dlls/main.dll, plus the source (the mod ships its source).
stage="$out/stage"; rm -rf "$stage"; mkdir -p "$stage/$name/dlls"
cp "$manifest" "$stage/$name/mod.json"
cp "$out/$name.dll" "$stage/$name/dlls/main.dll"
if [[ $target == mod ]]; then cp "$here/src/defer.cpp" "$here/src/ue4ss_abi.hpp" "$stage/$name/"; fi
rm -f "$out/$name.zip"; (cd "$stage" && zip -qr "$out/$name.zip" "$name")
objdump -p "$out/$name.dll" | grep -E 'start_mod|uninstall_mod' >/dev/null || { echo "exports missing"; exit 1; }
echo "built $out/$name.zip"
