# DevBridge (development only)

A Lua REPL into the running game for research and quick iteration. It runs Lua that you drop in a file, on the game
thread, and writes the answer back. **Never ship it, and disable it for normal play**: it runs whatever code is in its
folder.

## Use

1. Import `DevBridge.zip` in the launcher, enable it, and launch.
2. From this repository:
   ```sh
   tools/bridge.sh -e 'return FindFirstOf("PlayerController")'
   tools/bridge.sh probe.lua
   ```
   `tools/bridge.sh` writes `Mods/DevBridge/bridge/in.lua` atomically, waits for `bridge/out.txt` (30 s,
   `BRIDGE_TIMEOUT`) and prints it.

Inside a chunk:

| Name | What |
|---|---|
| `print(...)` | output to `out.txt` (not `UE4SS.log`); `log(text)` writes to `UE4SS.log` |
| `return a, b` | return values are printed as `=> ...` |
| `S` | a table that survives between chunks. Keep paths or addresses in it, not UObjects |
| `props(objOrClassOrPath [, filter])` | every property (own and inherited) with type and offset |
| `funcs(objOrClassOrPath [, filter])` | every UFunction with its parameters and flags |
| `comps(actor)` | the actor's components |
| `show(v)`, `full(o)`, `fname(o)`, `valid(o)` | formatting helpers |

All UE4SS globals are available. Useful ones:
- `GenerateUHTCompatibleHeaders()` and `DumpAllObjects()`: full reflection dumps into the launcher folder. They take a
  while and freeze the game until done.

**Do not call `RestartMod`** (on this mod or any other). On 2026-11-27, restarting DevBridge from a chunk froze the
game for good: the game thread was blocked on a lock in UE4SS. Restart the game to load changed Lua.

## Cost

While idle: one failed `io.open` every 250 ms. A chunk runs synchronously on the game thread, so a slow chunk is a
hitch.
