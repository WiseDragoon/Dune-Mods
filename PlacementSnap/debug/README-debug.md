## DEBUG BUILD: a trail of every call into the game

This copy of Placement Snap is for finding a crash. It is the same mod, plus `Scripts/trail.lua`, which writes every call the mod makes into the game to two files in this folder, `trail_a.txt` and `trail_b.txt` (they take turns, 20000 lines each), and flushes each line before the call runs. After a crash, the last line of the newer file names the call that was running: the file and line of the mod's code, the method or property, and the row or class name it was asked for.

It changes nothing in the game. It costs some time on every call, so the game may run a little slower while an item's preview is out. When the crash has been found, put the normal Placement Snap folder back.

What to do:
1. Install this zip the way you installed the last Placement Snap build (your settings in `mod.ini` stay), and start the game (do not use RestartMod).
2. Play and build as before. If the game crashes, tell me: I read the files and the game's own crash log myself.
3. You can start the game again after a crash: the files of the session before are kept as `trail_a.txt.prev` and `trail_b.txt.prev` for one more start. Tell me before you start it twice.
