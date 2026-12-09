# Dungeon difficulty unlocks by clear time (feasibility, 2026-12-08/09)

The user, 2026-12-08: dungeons ("Testing Station No. 24", "The Facility", "The Old Quarry"...) make you pick a difficulty;
you can only start at 3 and each level opens only after you beat the one before. They want the unlock to depend on how
fast the dungeon was cleared. **Starter rule, to be refined later:**

- Cleared in 15:00 or less on the clock: unlock **10 levels above the difficulty that was run** (not above the highest
  unlocked: run at 5, fast, with 10 already unlocked: up to 15, not 20).
- Then 1 level less for each 2-minute block that has started after 15:00, floor of 5 levels. The user's own table (2026-12-09):
  16:59 = 9, 17:00 = 9, 17:01 = 8, 19:00 = 8, 19:01 = 7; 19 min = 8 and 25 min = 5 as first said. As a formula, with `t` the
  whole seconds on the HUD clock: `levels = 10 if t <= 900 else max(5, 10 - ceil((t - 900) / 120))` (the 5 is reached at
  23:01).

Static analysis (strings, `.pdata`, capstone via WiseCore's `research/re/relib.py`, the save read as a copy) on
2026-12-08, then **live read-only probes on 2026-12-09** (the user stood at the Electric testing station; the game's
exe of 2026-12-05, SHA-256 prefix `73b43146b8e0762d`; RVAs relative to the image base). **[proven]** = read from the
disassembly, the reflection names, the save or the live game; **[inferred]** = a reading of it.

## Verdict

**Possible with Lua only (no native hook); proven in game on 2026-12-09 (T1 to T3 below).** The unlock is not a stored
flag: the game computes it on every check from an in-memory list of the player's best completion per dungeon. A Lua write to
an entry of that list moves the difficulty dialog and the check that applies the choice (a difficulty the unmodified game
refuses was accepted and run), and the run's start and end times can be read exactly. The mod raises the entry of the
dungeon just cleared and keeps its own copy in a file so it survives a restart.

## What the game does

**The unlock rule [proven in the exe]**, `GetMaxUnlockedDifficulty(dataAsset)` at **0x3a67870** (callers: the dialog
0x40a4400, its refresh 0x407a770, the two clamps 0x3a6d200 / 0x3a89a30, the slider max 0x3a67980):

    minDiff     = max(1, min(asset.Min, asset.Max))                 asset.m_Data.Difficulty = { Min, Max }
    best        = the player's best completed difficulty for this dungeon (0 if none)
    maxUnlocked = max(minDiff, min(asset.Max, factionMax, max(best, minDiff + 1) + 1))

So the game unlocks `best + 1`; a fresh player gets `minDiff + 2`. **Live: the Electric asset has `Min = 1, Max = 999`**, so
a fresh Testing Station opens at 3, which is what the user sees, and the dungeon itself has no practical top.

**Where `best` lives [proven live].** `DungeonCoordinatorComponent` (one instance, found with
`FindAllOf('DungeonCoordinatorComponent')`) has the struct property **`m_BestCompletionStats = { bIsValid, Collection }`**;
`Collection` is a `TArray` of `{ DungeonName (FName), Difficulty, DurationMs, PlayersNum }`, one entry per dungeon the
player has completed (0x14 bytes each; the exe finds an entry by comparing its FName with the asset's own name). **Live
2026-12-09 it held exactly the user's save:** Radiation 3 (657,305 ms), Fire 3 (548,508), Electric 3 (908,743), Poison 3
(520,117), Facility 6 (1,064,443). The property has a RepNotify (`OnRep_BestCompletionStats`) and sits beside the RPC
`ServerSetDifficulty(scalingComponent, int)` in the reflection tables. (The first guess, that the list is on
`DungeonPlayerCharacterComponent`, was wrong: it does not have the property.)

**The choice is clamped in code, not only in the dialog [proven in the exe].** 0x3a6d200 (the sender) and 0x3a89a30 (the
server's apply) both do: if the scaling component's difficulty is still 0 and it is not locked, apply `clamp(requested,
minDiff, maxUnlocked)`. The dialog (`OnDifficultyChanged`, 0x4096a20) only warns. All read the same list, so raising the
list moves the dialog and the clamp together (to be shown by T2).

**The cap the mod cannot move: the faction curve [proven live].** `asset.m_Data.FactionDifficultyScaling` is a float
curve, `FactionTierLevelToDungeonDifficulty`: tier 0 and 1 give 1, then tier N gives N (read live for 0 to 12). Below the
top faction rank `factionMax` is that value, at the top rank only the asset's `Max`. So **a player at faction tier 6 can
never be unlocked past difficulty 6, whatever the mod writes**: the user's tier is not known yet (T2 shows it: the slider
stops there). The mod does not touch the curve.

**The run [proven for the names live, for the meaning in the exe].** `DungeonScalingComponent.m_State = { Difficulty (0
until chosen), PlayerCount, StartTime, bIsCompleted, CompletionTime, bIsSettingDifficulty }`; live at rest:
`Difficulty=0 PlayerCount=1 bIsCompleted=false bIsSettingDifficulty=false`. The handler on its OnRep (0x3a6ea30) logs
"Dungeon %s completed at difficulty %i. It took %f (s)" with `(CompletionTime - StartTime) * 1e-7`: 100 ns ticks, so
`FDateTime`-like. The per-player `DungeonParticipantState` has `SpentTime`, `LastTime`, `bIsInside`. The lock flag
`m_bLockDungeonInstanceOnDifficultySelection` is on the dungeon actor, not on the component.
**Reading the times from Lua [proven live, T3].** `StartTime` and `CompletionTime` are `FDateTime` structs with no readable
fields, and `KismetMathLibrary:UtcNow()` / `Subtract_DateTimeDateTime` come back as empty tables (do not use them). What
works: pass the struct userdata to `GetYear / GetMonth / GetDay / GetHour / GetMinute / GetSecond / GetMillisecond`
(unset reads 0001-01-01 00:00:00.000). In the run of 2026-12-09 `StartTime` read `03:31:23.378` UTC (the log's own wall
clock said 03:31:24: **the timer is the real UTC clock**) and `CompletionTime` `03:50:13.675`, a span of **1130.297 s**; the
HUD showed 18:50 (so the HUD truncates to whole seconds) and the save's row has `duration_ms = 1130297`: **the stored
duration is exactly CompletionTime - StartTime, to the ms, and no stopwatch of the mod's own is needed.** Day/month are in
the getters, so a run over midnight UTC still subtracts (add 86400 s when the day differs).
**Pausing does not stop the timer [proven]:** the user paused 43-44 s with the Esc menu open (SinglePlayerPause) at about
8:17 and the HUD kept counting; the span is wall time. So the rule is not exploitable by pausing, and it also does not
forgive a pause.

**The game's record [proven].** The save has `dungeon_completion(dungeon_id TEXT, difficulty, duration_ms, players_num)` and
`dungeon_completion_players`; the list above is its "best" per dungeon (`difficulty DESC, players_num ASC, duration_ms ASC`).
The call that writes it was not located; the database layer is native and no reflected function wrapping it was found, so
the design reads the result instead of intercepting the call.

**Lesson for every probe:** in this UE4SS build a property that does not exist reads as a `TrivialObject` placeholder, not
nil. A name is real only when the value is a number, bool, string or the expected struct/array type.

## Design (if T2 passes)

- A pass like GameTweaks' others (poll, no hook): watch `DungeonScalingComponent.m_State.bIsCompleted` go false to true;
  take the difficulty run (`m_State.Difficulty`) and the time (`CompletionTime - StartTime` by the date getters, whole
  seconds as the HUD shows); compute `levels(t)`; `best' = max(entry.Difficulty, difficulty + levels - 1)` (the game adds its own +1, so "unlock up to 15" is an entry of 14). Never lower an entry.
- Write only the **`Difficulty` int of the existing entry**. Never write `DungeonName` (an FName: a Lua string there is the
  2026-12-08 crash) and never insert an entry; the run that just ended makes the game create it (T3 confirms).
- Keep `dungeon -> boosted best` in a file of the mod, and write it back on every pass while the entry is lower (the game
  rebuilds the list from its own save on a load and may rewrite it on a completion). Remove the mod and the game's own
  unlocks are back; the game's save is never touched. The dialog's "Highest beaten difficulty" shows the boosted value.
- The six runs already saved are granted once from the file (the user: "everything else sounds right", default accepted).
  Under the rule: Electric 3 in 15:08 = 9 levels (12), Radiation, Poison, Fire 3 in 10:57, 8:40, 9:08 = 10 (13),
  Facility 5 in 34:22 = 5 (10), Facility 6 in 17:44 = 8 (14): entries 11, 12, 12, 12 and 13 (Facility), capped by the
  faction tier.
- One file per save if they use more than one world (default accepted).

## Tests

- **T1, read-only (`probe_dungeons.lua`): DONE 2026-12-09.** All of the above marked live.
- **T2, in-memory write (`t2_set_best.lua`): DONE 2026-12-09, PASSED.** Electric 3 raised to 6 in memory (read back, still 6
  in a separate call 30 s later: the game does not put it back by itself). The user opened the dialog: max unlocked 7, the
  slider reached 8 (the game always allows one step more than it lets you pick), "Highest beaten difficulty" read 6
  (labelled "personal best"), no faction message (so their faction tier is at least 7).
- **T3, one dungeon run with `t3_run_logger.lua`: DONE 2026-12-09, PASSED.** With the entry at 6 the user chose difficulty 5,
  which the unmodified game refuses (max unlocked would be 4): the game accepted it (`m_State.Difficulty = 5`), so **the
  clamp that applies the choice reads the same list as the dialog and a Lua write moves both.** After the kill (18:50 on the
  HUD) the in-memory entry stayed at 6 (the run, 5, was not better) and the save's new row is `(Electric, difficulty 5,
  1130297 ms, 1 player)`: the game records the difficulty RUN, never the list's value, and the times as above.
  **Not seen (the run was lower than the entry):** whether the game updates or adds an entry in memory when a run beats it,
  and whether it would overwrite a boosted one. The mod does not depend on it (it writes `max(entry, target)` on every
  pass and keeps its own file), but a first-ever clear of a dungeon (no entry yet) can only be boosted once the game has
  made the entry: the mod must log every change of the list so the next real runs show it.
- Left at the end of the tests: Electric's in-memory entry set to 5 (what the save now says), the logger stopped.
- **T4, is the unlock per dungeon, and is the formula right (`t4_unlock_watch.lua`): DONE 2026-12-09, 7 OF 7.** The user went to
  each dungeon and read the highest value with no warning; the watcher had predicted each from the live list and asset:
  Electric (entry 5) 6 / 6, Poison (3) 4 / 4, Fire (3) 4 / 4, Radiation (3) 4 / 4, Facility (6, asset Min 3) 7 / 7, Station 24 =
  `DA_Dgn_024_Darkness` (no entry, never done) 3 / 3, the Old Quarry = `DA_Dgn_Pit` (no entry, never done) 3 / 3. So the
  unlock is **per dungeon**, my in-memory writes on Electric did not touch any other, `maxUnlocked = max(minDiff, min(Max,
  max(best, minDiff + 1) + 1))` is exact, and the Facility's Min of 3 is why its first run could be at 5 (3 + 2). Assets seen:
  all Min 1 / Max 999 except the Facility (3 / 999). A dungeon never completed has **no entry** in the list: Darkness and Pit
  are the two real first-clear tests for the mod (does the game create the entry in memory on a first clear?).

## Built: GameTweaks 0.3.0 (2026-12-09), not yet run in game

`Scripts/main.lua` (third pass, `applyDungeons`), `Scripts/tweaks.lua` (the rules), `Scripts/dungeon_records.lua`
(`dungeon_unlocks.txt`), tests `tests/tweaks_test.lua` (190) and `tests/main_test.lua` (212), packaged to
`~/Downloads/Mods/Dune/GameTweaks-0.3.0.zip`. Not committed, not published (the user's wish: after they try it).

Decisions, beyond the design above:
- **One records file, not one per save:** the game keeps a single save (`game.db`) per Steam account, and no stable save id was
  found. A new world would reuse the old file: delete `dungeon_unlocks.txt` then.
- **Records are the entry the rule earned per dungeon (difficulty run + levels - 1), only ever raised.** Two sources: the live scan
  of finished runs (every 2 s, `bIsCompleted`, idempotent, once logged per run), and the game's own best run in the list
  (`Difficulty`, `DurationMs`) each time that entry has a new value (first sight, a better run, a reload of another save).
  That second source is the "saved runs count once" and also catches a run the live scan missed.
- **Two-way apply** (advisor's point): each pass an entry is set to `max(the game's own value, wanted)`; the game's own value is the
  entry as first seen or as last changed by something that is not the mod (tracked per list: a coordinator left from an earlier
  world has a list of its own). So turning a setting off puts the game's value back at once, as the other two passes do.
- **Global setting (`GlobalDungeonUnlocks`, off; asked by the user 2026-12-09 mid-build):** wanted = the highest record of any
  dungeon, for every dungeon that HAS an entry. It cannot reach a never-cleared dungeon (Darkness, the Old Quarry): no entry, and the mod never adds
  entries to the game's array. Past clears count when it is switched on. The user was told.
- **Run time guards:** both times with a year of 2000 or later (an unset one reads year 1), the end at least 1 s and at most 30 days
  after the start, days-from-civil arithmetic (no time zone), `floor(ms / 1000)` as the HUD. A list entry's `DurationMs` under
  1000 earns nothing.
- Settings with ranges: `DungeonUnlock` (on), `DungeonFastMinutes` 15 (1-120), `DungeonFastLevels` 10 (1-100),
  `DungeonStepMinutes` 2 (1-60), `DungeonMinLevels` 5 (1-100, never above the fast levels), `GlobalDungeonUnlocks` (off).
  Entries are capped at 998 (the game's top is 999 and it unlocks entry + 1).

What the first live run must show (the mod logs each): the `the game's list of best completions:` line at start; one `earned up to`
line per dungeon at the first start (Electric 13, Radiation 13, Poison 13, Fire 13, Facility 14 with the shipped numbers); then a
real clear: `earned up to` or `nothing to add`; and for the Old Quarry / Station 24 first clear whether the game makes an entry
(`has no entry in the game's list yet` then `the game made the list entry of`) and what it does on a run that beats the entry
(`the game changed the list entry of`). The user's Electric entry was set to 5 in memory by the T3 cleanup: a restart is needed for the first run
(the retro grant reads the entry, and that one still has the old 908743 ms).

## Live result of the mod (2026-12-09, UE4SS.log of the user's run)

- First start (04:53): the five saved runs earned (Radiation, Fire, Electric, Poison up to 13, the Facility up to 14) and all five entries
  raised, as the offline tests expect.
- A clear of Electric at difficulty 13 in 5:05 (04:58): **the game rewrote its own entry when the run beat it** (`5 (1130297 ms) -> 13
  (305952 ms)`, logged as "the game changed the list entry"), the mod took that as the game's own value, earned 23 (13 + 10) and wrote
  22 into the entry: the user got unlock 23. Poison stayed 13 (shared off) and the Old Quarry 3 (never cleared, no entry).
  So the open question "does the game update an entry on a run that beats it" is answered YES (a higher difficulty than the entry).
  Still open: the first clear of a dungeon with no entry (Station 24, the Old Quarry).
- 05:00 (leaving the dungeon): the game rebuilt its list; the mod raised all five entries again ("was set back (1 time)" in the log:
  harmless, the reload is normal). The log line said "nothing to add (already up to difficulty 23)" for the live clear because the saved-run
  path (the game's new entry) had earned it in the same pass; cosmetic.
- Released on Nexus as a beta, version 0.3.0 kept: mod 126, file 955, `mod.json` "nexus" channel "stable" (only value known to be valid;
  "beta" is a guess). Page text: `mod-pages/GameTweaks.txt` (not tracked); the other nine pages list Game Tweaks.
