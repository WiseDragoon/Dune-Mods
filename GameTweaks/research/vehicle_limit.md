# The vehicle limit per player in DuneSandbox-Win64-Shipping.exe

Static analysis (WiseCore's `research/re/relib.py`: capstone, `.pdata`, string and RIP-relative cross-references) and live
reads through the DevBridge, 2026-12-07. The exe is the one of 2026-12-05: SHA-256
`73b43146b8e0762d14c3bb076447179803fc7c227f60360c2cc71afa9dfb6aa1`, preferred base 0x140000000. RVAs are relative to the
image base. The exe has no RTTI; functions are named from their strings and from what they do. **[proven]** is read
from the disassembly or live; **[inferred]** is a reading of it.

The user's message when it happens: "Vehicle limit reached 10/10".

## The variables

Four adjacent console variables, each registered by a static initializer that calls the console manager's vtable slot 7
(`+0x38`: register a variable by reference to an int: name, `int32&`, help text, flags 0) and wraps the result in an
`FAutoConsoleVariableRef` (vtable 0x8b58a08; the `IConsoleVariable*` sits 8 bytes into the object). All with flags 0
(not cheat, not read-only).

| Variable | Initializer | The int (`.data`, start value) | The object / its `IConsoleVariable*` | Live 2026-12-07 | Help text |
|---|---|---|---|---|---|
| `Vehicle.MaxVehiclesPerPlayer` | 0xb43ee0 | 0xbd50618 = **10** | 0xc159938 / 0xc159940 | 10 | "Limits players to spawn or claim vehicles up to the number set in this variable. If 0: no limit." |
| `Vehicle.MaxVehiclesWarning` | 0xb43f50 | 0xbd5061c = **8** | 0xc1599f0 / 0xc1599f8 | 8 | (none of its own found) |
| `Vehicle.MaxVehicles` | 0xb43e70 | 0xbd50610 = -1 | 0xc159950 / 0xc159958 | -1 | "Limits the number of vehicles by rejecting attempts of players trying to assemble or restore vehicles." |
| `Vehicle.MaxActiveVehicles` | 0xb43e00 | 0xbd50614 = -1 | 0xc159640 / 0xc159648 | -1 | "Limits the number of active vehicles by rejecting attempts of players trying to enter seats." (read in 0x4d151a0, which logs "MaxActiveVehicles reached: VehicleMetrics.TotalActive:%d >= MaxActiveVehicles:%d") |
| `Vehicle.MaxVehiclesForSpawner` | 0xb6c580 | not read | not read | 400 | "Limits spawners to spawn vehicles up to the number set in this variable." (not about players) |

The ints have **no reader at all** besides their initializer (a scan of all of `.text` for RIP-relative references, and
of the whole image for absolute pointers): the game reads the variables **through the `IConsoleVariable` object**,
`mov rcx, [0xc159940]; mov rax, [rcx]; call [rax + 0x90]` (`GetInt`). So the value is read fresh on every check, and a
write through the console (which updates the int the object refers to) is seen at once. **[proven]** (the scan found 32 904
references to the console manager's pointer, 0xc174c20, so it works; the neighbouring variables' ints do have readers.)

## Who reads `Vehicle.MaxVehiclesPerPlayer` (0xc159940): every one is a `GetInt()`, none writes

| Function | What it does |
|---|---|
| **0x4f1dff0** (callers 0x3716860, 0x371abd0) | The server-side check, a function on the character: **`cmp [count struct + 4], limit; jl ok; mov bl, 0x12`**: a count that has reached the limit fails with result 0x12 **[proven]** (that 0x12 means "vehicle limit" is **[inferred]**). It reads `Vehicle.MaxVehicles` too (0xc159958, `<= -1` skips it). The limit has no `> 0` guard here: a limit of 0 would refuse everything, whatever the help text says |
| 0x3361810 (callers 0x46cf660, 0x4f6a6a0, 0x4f96e10) | A "is the limit reached" bool. Net mode (0x6e4fa80) below 3 (standalone, server): tail-calls 0x4f30640. A client: `limit = GetInt(); limit > 0 && count(0x3361350) >= limit` |
| 0x4f30640 (callers 0x3361810, 0x4961eb0, 0x4f96e10) | The server half of that, `(character) -> bool`: `limit = GetInt()`; `<= 0` returns false (no limit); on a client (net mode 3) it falls through to a count of 0; otherwise it queries the player's count (type 2, 0x498d5b0: `{type; count at +4}`) and returns **`count >= limit`** (`cmp ebx, esi; setge al`) **[proven]** |
| **0x46cf660** (a vtable function, 0x9d66278) | Builds the message: the FText `UI/VEHICLE_LIMIT_REACHED` (global 0xc13cd48, made by the initializer 0xad3aa0) formatted with the named arguments **`current`** and **`max`**; `max` is this variable. So "Vehicle limit reached {current}/{max}" shows the setting. **[proven]** for the arguments; the English text is the user's report |
| 0x4f96e10 (a vtable function, 0x9fd0700) | The other user of the message (global 0xc15ff80, initializer 0xb71d70); calls 0x3361810 and 0x4f30640: an interaction's "can't, because" text **[inferred]** |
| **0x441f650** (caller 0x4436240) | The vehicle count notice: for each entry of type 2 (`{byte type; int count}`, 8 bytes): `limit = GetInt()`, skipped when `<= 0`; severity **Error** (global 0xc12b680) when `count >= limit`, **Warning** (0xc12b6d0) when `count >= Vehicle.MaxVehiclesWarning`, else **Info** (0xc12ba70); stores the count and the limit **as bytes** (`+0x98`, `+0x99` of the notice: 255 at most) and sends it through a virtual call (`+0x328`) |
| 0x44208f0 (a vtable function) | Stores the limit as a byte (`+0x99`) in a notice |
| 0x4951b40, in 0x491d750 (a client function) | Copies an array of 0xb0-byte entries into a list, stopping when the list holds `limit` entries (`limit > 0`): a displayed list cut to the limit **[inferred]**: UI, not the persisted vehicles |

`Vehicle.MaxVehiclesWarning`'s one reader is 0x441f650 (the Warning severity). Named strings that belong: the notice kinds
`VehicleLimitInfo`, `VehicleLimitWarning`, `VehicleLimitError` (0xa5a050, 0xa5a1b0, 0xa59ef0) and
`UVehicleLimitErrorNotificationData`; `EVehicleBackupToolNotificationType::RestoreFailVehicleLimit` (the vehicle backup tool
has its own failure for it). Their callers were not followed.

**Nothing deletes, recovers or moves a vehicle over the limit**: the readers are the check (0x4f1dff0 and its bool
wrappers), the message, the notice and a list. So a player above the limit (the setting lowered, the mod removed) keeps
every vehicle and only fails the check when getting another. **[proven]** for the eight readers; not proven for code that
holds no reference to the variable at all (none was looked for; a deletion would have to know the limit).

Nothing in the exe writes the variable: its name string (UTF-16, 0x9f7a250) has one reference, the initializer.

## Writing it

`KismetSystemLibrary:ExecuteConsoleCommand(pc, 'Vehicle.MaxVehiclesPerPlayer 50', pc)`, read back with
`GetConsoleVariableIntValue` (it answers 0 for a variable the game does not have). The same call works for other
variables in the shipping game: `dw.UseBuildingSystemActionMaxAllowedDistanceCheck` (DragBuild),
`r.Nanite.LoadFallbackMeshGeometryInCookedBuilds` (WiseCore). And for *these* variables, seen live 2026-12-07 (see the status).

## Status (2026-12-07)

- Proven: the reads above, and the live values (10, -1, 400, -1, 8).
- **The write and read-back, seen live 2026-12-07 07:54 UTC** (GameTweaks 0.1.0, started with the game): `UE4SS.log`
  `[GameTweaks] the game's own vehicle limit: 10 (warning at 8)`, a first pass with `no player controller yet`, and 12 s
  later `vehicle limit set: 20 (warning at 18)` (the mod reports a write only after it reads back); `DuneSandbox.log`
  `Log: Vehicle.MaxVehiclesPerPlayer = "20"` (the console's echo). So `probe_vehicle_write.lua` was not needed.
- **Seen by the user 2026-12-09** (GameTweaks 0.3.0): 14 vehicles owned, and the game's own message "14/20 vehicles" when the vehicle
  backup tool is held: the raised limit is what the game counts against.

## Re-checking after a patch

1. `tools/bridge.sh GameTweaks/research/probe_vehicle_limit.lua`: the five values (10, 8, -1, -1, 400).
2. `python3 probe_strings.py Vehicle.MaxVehiclesPerPlayer` (in `WiseCore/research/re`) gives the initializer; the global
   its `FAutoConsoleVariableRef` is built in has the readers above (scan for the object's `+8` field with
   `rip_refs`). Check that no new function reads the *int* directly (it had no readers), and that the check still
   compares a count against `GetInt()` (0x4f1dff0: `cmp dword ptr [rbx + 4], eax` after the call).
3. The mod's own log is the check for the write: `vehicle limit set: N (warning at M)` in `UE4SS.log` (or
   `tools/bridge.sh GameTweaks/research/probe_vehicle_write.lua`, which changes the two variables for a moment and puts
   them back; not while the user is testing something in game).
