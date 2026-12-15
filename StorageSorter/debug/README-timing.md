## DEBUG BUILD: a timer for the stutter that comes once a second

This copy of Storage Sorter is for finding what makes the game stutter once a second after travelling. It is the mod as it stands now, with the speed-ups made for this problem, plus `Scripts/trail.lua`, which times every function the mod gives the game to run later (its timers and hooks) and every search for game objects the mod makes (`FindAllOf` and the like). Anything that takes 3 milliseconds or more is written to `slow.txt` in this folder, with the file and line of the mod's code and the time of day (UTC). Every 30 seconds it also writes one SUMMARY line with the places that used the most time in that half minute, slow or not. When a timer or hook takes 15 milliseconds or more, its line also says how many searches it made and which functions ran most of its Lua code, so the line says what the time was spent on.

The timer changes nothing in the game and it does not write anything about your base or your items. It is meant to cost next to nothing, but it is a test build, so tell me if the game runs worse than usual with it installed. This Storage Sorter is newer than the one you had, so it also has the features added since, among them Blacklist and Trash chests, which is on by default. To switch it off while testing, set `ChestLists=false` in `mod.ini`. Storage Sorter runs a check once a second, and four more several times a second, even when its features are switched off, so this build shows which of them takes the time.

An example of a line in `slow.txt`: `SLOW 41.3 ms call game.lua:212 global FindAllOf("BP_SpiceSiloContainer_C") [22:23:41 UTC, process 812.4 s]` means that one search for all objects of that class took 41.3 milliseconds, at line 212 of `game.lua`.

What to do:
1. Install this zip and the other debug zip (Storage Sorter and WiseCore both have one) the way you installed the normal mods. Your `mod.ini` settings stay. Start the game, and do not use RestartMod.
2. Play as before and make the same trip that brought the stutter on: from your base to another map, such as Arrakeen or Smuggler's Run. Stay in the new map for a few minutes while the stutter is there.
3. Close the game the normal way. Then send me four files: `slow.txt` from the Storage Sorter folder, `slow.txt` from the WiseCore folder, `UE4SS.log`, and the game's own `DuneSandbox.log` (the one you sent before), which says when each map was loaded.
4. Put the normal Storage Sorter and WiseCore back.
