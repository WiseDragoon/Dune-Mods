# Console Hook Deferral (UE4SS C++ mod, Linux/Proton fix)

A native UE4SS mod for Dune: Awakening that lets C++ mods register a console command early in start-up under Proton,
where UE4SS's hook for it froze the game (NBS Core 1.6.15 registered one there). It touches no other mod: it changes
one UE4SS function in memory, for the first seconds of the game.

Status (2026-11-24): works. With it enabled, NBS Core 1.6.15 loads, the game reaches the menu and saves load.

**Not needed any more (2026-12-04):** since 1.6.17 (2026-12-02), NBS Core no longer registers its console command
during start-up, and the mod has had nothing to hold back in any session since (`defer.log`: "registering 0 deferred
callback(s)"). It is harmless to keep, and can be retired.

## The problem

With NBS Core enabled, every launch under Proton died 10–50 ms after NBS's native module started, with
`Ran out of memory allocating 137438953472 bytes` (or 80 GB, 64 GB) in `DuneSandbox.log`, then a frozen window: on the
black screen, or at "checking shaders" if `NBS/anchors.cache` was missing. It happened with NBS alone, on GE-Proton-latest
(Wine 11) and GE-Proton10-34, and with NBS 1.6.14 and 1.6.15. NBS without its DLL (scripts only) was fine.

## Root cause (bisected)

An independent probe mod (`research/probe.cpp`, no NBS code) registered the same UE4SS callbacks NBS Core registers in
`on_unreal_init`, empty, with the same `FCallbackOptions`, then bisected them:

- Only **`RC::Unreal::Hook::RegisterProcessConsoleExecCallback(std::function<void(TCallbackIterationData<bool>&, UObject*,
  const wchar_t*, FOutputDevice&, UObject*)>, FCallbackOptions)`** crashes, about 37 ms after registering.
- LoadMap pre/post, EndPlay pre, StaticConstructObject post and EngineTick pre are all fine.
- The same console callback registered 30 s later, from `on_update` at the menu, is fine.

So the crash is in UE4SS's hook path under Proton, not in NBS Core's own code.

When this is called, UE4SS inline-patches the game's `UObject::ProcessConsoleExec` (build 26592269: RVA `0xDE48D0`,
VTableLayout slot 88 / offset `0x2C0`, 6705 vtable entries point at it). The first 14 bytes become
`mov rax, <hook>; push rax; ret`. Doing that while the game is still starting (frame-0 asset loading or the shader
precompile) makes a game or render thread read a garbage `TArray` count under Proton, and `ResizeGrow` asks for
INT32_MAX × 64 bytes. UE4SS's own Lua layer installs the same hook a little later in every session without harm.

NBS Core 1.6.15 registered its `nbs` console command this way in `on_unreal_init`. We sent its author a report with
logs and winedbg backtraces of every thread (November 2026). Since 1.6.17, NBS Core no longer registers it during
start-up, and the crash doesn't happen with it.

## What the mod does (`src/defer.cpp`)

1. **Constructor** (`start_mod`): UE4SS calls it at process start for every C++ mod, before any mod's `on_unreal_init`. It
   looks up the mangled export
   `?RegisterProcessConsoleExecCallback@Hook@Unreal@RC@@YA_KV?$function@$$A6AXAEAV?$TCallbackIterationData@_N@Hook@Unreal@RC@@PEAVUObject@34@PEB_WAEAVFOutputDevice@34@1@Z@std@@UFCallbackOptions@123@@Z`
   in `UE4SS.dll` with `GetProcAddress`. It saves the export's first 12 bytes and overwrites them with
   `mov rax, imm64; jmp rax` to its own `Replacement`.
2. **Replacement**: it checks the caller with `_ReturnAddress()`.
   - Calls from **inside UE4SS.dll** (its Lua layer) are passed through: restore the bytes, call, re-patch.
   - Calls from **mods** are queued (callback, a copy of the options, the caller module). The caller gets a fake id
     from `0xDEF0000000000001`.
3. **Release**: two seconds after UE4SS's event loop first calls `on_update`, the original bytes are restored for good
   and the queued callbacks are registered for real, in order. The real ids are logged.
4. Logs go to `<mod>/dlls/defer.log`:
   ```
   watching mods' console-command registrations until the event loop runs
   deferred a console-command callback from NBSCore\dlls\main.dll
   event loop running: restoring UE4SS's function and registering 1 deferred callback(s)
   registered for NBSCore\dlls\main.dll -> id 0x400000000000006
   ```

Load order does not matter: all C++ mod constructors run before any `on_unreal_init`.

Caveats:
- A mod that unregisters its console callback by id before the release would pass a fake id. NBS doesn't.
- The fake id is not the real one afterwards.
- If the export isn't found (a different UE4SS build), the mod logs `UE4SS export not found: nothing changed` and does
  nothing.

**NBS license constraint:** NBS must not be decompiled, patched or re-created. This mod changes only UE4SS, which is MIT,
in memory. Keep it that way.

## Files

| Path | What |
|---|---|
| `src/defer.cpp` | the mod |
| `src/ue4ss_abi.hpp` | hand-written UE4SS ABI: the `CppUserModBase` layout with virtuals in UE4SS order, `FCallbackOptions` as 72 raw bytes with imported ctor/copy/dtor, and the `Register*Callback` declarations. Needed because UE4SS's `UEPseudo` (Unreal) submodule is private, so the real headers don't build. |
| `mod.json` | WPS manifest (schemaVersion 2, `type: native`, id `ConsoleHookDeferral`). It pins game build 26592269 and UE4SS `3.0.1-1140-gf58e8f84`. |
| `build.sh` | builds `build/ConsoleHookDeferral.zip`, or `./build.sh probe` for `build/UE4SSHookProbe.zip` |
| `research/probe.cpp`, `research/probe.mod.json` | the bisect probe (see below) |

## Building on Linux

```
./build.sh            # -> build/ConsoleHookDeferral.zip (mod.json, dlls/main.dll, source)
```

Install by importing the zip in the Dune Launcher, or by unzipping it into `<launcher>/Mods/`.

Toolchain:
- `clang-cl` and `llvm-dlltool-21` (LLVM 21 packages) and `objdump`.
- `rust-lld` from any rustup toolchain, used as the PE linker (`-flavor link`). Override with `LLD=`.
- MSVC CRT and Windows SDK headers/libs splatted by xwin into `~/Git/dune-mods/.xwin`. Override with `XWIN=`. To recreate:
  `cargo install --locked xwin && xwin --accept-license --arch x86_64 --variant desktop splat --output ~/Git/dune-mods/.xwin`
- `UE4SS.dll` from the runtime, used to generate the import library (`build/UE4SS.def` → `UE4SS.lib`). The default is the
  launcher's `Runtime/ue4ss/UE4SS.dll`; override with `UE4SS_DLL=`. Expected sha256 for WPS 2.1.3:
  `94c2ebd3ca9f4c4212898d727df5482937f586771c67502635ebd4367422052a` (4256 exports).

Compiler flags: `/std:c++20 /O2 /MD /EHsc`. `/MD` matters: `std::function` and `FCallbackOptions` cross the DLL boundary,
so the mod must share UE4SS's dynamic MSVC runtime (msvcp140/vcruntime140).

UE4SS source for reference: `~/Git/ue4ss-probe/ue4ss`, a clone of https://github.com/UE4SS-RE/RE-UE4SS at
`f58e8f840243d60e29d46e9bb2fcc2919ef6f926`. The `RC::Unreal::Hook` implementation is in the private `UEPseudo`
submodule, so it isn't in the clone. UE4SS's own Lua-layer call is in `UE4SS/src/Mod/LuaMod.cpp`. Headless Ghidra 12.2
(`~/Downloads/ghidra_12.2_PUBLIC`) was used for the binaries instead.

## Research probe (`research/probe.cpp`)

The probe is a C++ mod that registers empty UE4SS callbacks and logs to `dlls/probe.log`. `dlls/probe.txt` lists the
callbacks as words, in order:
- `loadmappre`, `loadmappost`, `sco` (StaticConstructObject post), `endplay`, `console`, `consoleold` (the old
  bool-returning overload), `tick`
- `delayN`: everything after it is registered N seconds later from `on_update`

With no file it registers NBS's full set. It also snapshots the first 24 bytes of `ProcessConsoleExec` and counts data
pointers to it before and after registering, then logs every change to those bytes. Its RVA is hard-coded for build
26592269. The probe is for diagnosis only; don't leave it installed.

## When something changes

- **New UE4SS in a WPS release:** check that the mangled export still exists (`objdump -p UE4SS.dll | grep
  RegisterProcessConsoleExecCallback`), update `mod.json`'s ue4ss version pin, rebuild, and check that
  `src/ue4ss_abi.hpp` still matches (`CppUserModBase` vtable order and `FCallbackOptions` size). If UE4SS fixes the
  hook timing, the mod can be retired.
- **New game build:** the mod itself doesn't depend on game addresses. Only `mod.json` `supportedBuilds` and the probe's
  `ConsoleExecRva` do.
- **NBS Core registers the command later** (since 1.6.17, 2026-12-02): `defer.log` has shown no deferred callbacks
  since, so the mod can be removed.
- **Ideas not done:** ship and enable it automatically from the Linux Dune Launcher.
