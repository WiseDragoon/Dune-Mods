---
name: test-mods
description: >-
  Tests this repository's Dune: Awakening mods - offline Lua tests, start-up log checks, and live in-game tests
  driven through DevBridge (portals between maps and on one map, parked-vehicle repair and refuel, blood tanks,
  ATM, Storage Terminal, damage numbers). Use it whenever the user asks to test, verify or check the mods or any
  one mod, to make sure nothing broke after a game update, to prove a change works in game, or to try a feature
  live, even if they do not say the word "test".
---

# Testing the mods

## Scope

Only our mods: the folders of this repository that have a `mod.json`. The launcher also holds third-party mods and the
shelved Dropship (switched off). Leave them out of the checks and out of the report: the user does not want to hear
about them.

## Before touching the game

- **Ask whether they are playing.** Do not work it out from the log or from the character moving: that guess has been
  wrong. If they are playing, only watch the log: no DevBridge calls, no setting changes.
- Check the bridge answers: `tools/bridge.sh -e 'print(1)'`.
- Note where the character is (`.claude/skills/test-mods/scripts/game.py 'position()'`) and put it back at the end.
- Live tests use things from their save (residue, fuel, welding wire). Count it for the report.
- Screenshots (`tools/shot.sh`) grab whatever window is on top at those coordinates, and have caught the user's work
  chat. Read the log and the bridge instead; take a screenshot only when they say the game is in front, and delete it.

Run every command from the repository root.

## Crash rules

Each of these has crashed or hung the game:

- Check `valid(obj)` before calling anything on it, including what a call returned.
- Never restart a mod from Lua (RestartMod).
- Read named properties only: no walking all properties of a settings or other live object, no indexing a TArray of
  interactions and calling `:get()`, no reading the defaults of a class that was just loaded with LoadAsset.
- Do not call game functions that fill out-structs or take delegates (the travel API) from Lua.
- Do not keep an asset wrapper and set it back later; keep its path.
- Say so before trying a probe of a new kind, and tell them when they can reopen the game if it crashed.

## 1. Offline tests

```bash
for t in tools/{mod_settings_link,prompt_title,native,ghost,settings_upgrade,building_grid,spicevendor_catalog,trail}_test.lua */tests/*_test.lua; do lua5.4 "$t" > /dev/null || echo "FAIL $t"; done
```

No output means all passed. (`tools/container_source_test.lua` needs a folder argument and tests none of our mods.)

## 2. Installed copy and start-up

The launcher is `~/Downloads/Mods/Dune/Dune Launcher`: `Mods/<Id>` is what the game runs, `UE4SS.log` the live
session, `State/logs/` the earlier ones. Log times are UTC (the user is UTC-3).

```bash
L="$HOME/Downloads/Mods/Dune/Dune Launcher"; for d in */Scripts; do [ -d "$L/Mods/$d" ] && ! diff -rq -x shared "$d" "$L/Mods/$d" >/dev/null && echo "installed differs: $d"; done; diff -rq shared "$L/Mods/WiseCore/Scripts/shared"
```

A difference means a live result is about another version than the repository's: say so. Each mod then has a line in
the log (the version should match `mod.json`):

| Mod | Line to find | Live test |
|---|---|---|
| WiseCore | `[WiseCore] WC_... (added, from ...)` | covered by the others' pieces |
| Storage Sorter | `[StorageSorter] started (x)`, then `ready (x)` once a map has loaded | `vehicle_test.py`; Storage Terminal by hand |
| Portals | `[Portals] ready (x)` | `portal_hop.py` |
| Blood Tanks | `[BloodTanks] ready (x)` | `blood_test.py` |
| ATM | `[ATM] ready (x)` | by hand |
| Landsraad Hotline | `[LandsraadHotline] ready (x)` | by hand |
| Damage Numbers | `[DamageNumbers] ready (x)` | by hand |
| Elevator, Better Building (DragBuild), Placement Snap, Game Tweaks, Model Viewer, Improved Movement, Regis Tank | `ready` | none yet |
| More Plots | `limit set: 25 plots per base` | none yet |
| Hitch Meter | `ready: logs frames ...` | use its `HITCH` lines to spot stutters |
| Dev Bridge | `ready: watching ...` | the bridge itself |
| Single Player Pause, Console Hook Deferral | not installed | none |

Then look for errors of ours: `grep -E "Error|traceback|FAILED" "$L/UE4SS.log"`. Already seen: the Storage Sorter's
`FAILED, not split: the stack could not be taken` seconds after a confirmed trip to another map (its console refill
running while the map is left).

## 3. Read-only probe

`tools/bridge.sh tools/specialized_live_check.lua` checks the Storage Sorter's storage rules against the game
(`OK`/`BAD` lines; a second or two of hitch). It loads the code of the main checkout, and rewrites the tracked file
`StorageSorter/research/specialized_items.txt` there: revert it unless the new list is wanted.

## 4. Live tests

| Command | Passes when | Uses |
|---|---|---|
| `.claude/skills/test-mods/scripts/blood_test.py` (20 s) | pooled, purifiers filled, amounts restored | nothing |
| `.claude/skills/test-mods/scripts/portal_hop.py Survival_1 "Landing Pads" --across 3100` | dialog asked and cancelled | nothing |
| `.claude/skills/test-mods/scripts/portal_hop.py <map> <portal>` on a same-map portal | `crossed` line | 10 residue |
| `.claude/skills/test-mods/scripts/portal_hop.py Survival_1 Garage --confirm`, then `... PolarCap_1 Garage --confirm` | both arrive | 20 residue |
| `.claude/skills/test-mods/scripts/vehicle_test.py` (35 s) | repaired and refuelled from the base, own cells same | about 70-130 fuel, 6 welding wires |

Read [references/live-tests.md](references/live-tests.md) before running them (what each needs, the routes, the tests
done by hand, and what has never been exercised).

## After a game update

1. Find the new build's size: the header of `UE4SS.log` names the exe's bytes. Match sessions by that, never by file
   name.
2. `.claude/skills/test-mods/scripts/log_diff.py OLD_BYTES NEW_BYTES 'error|traceback|fail'` shows what only the new build logs.
3. Run steps 1 to 4 above.

## Report

Say for each mod how it was checked (offline, log, or live) and what was not exercised, what the run used from the
save, and that the character is back where it was. A failure comes with its log line.
