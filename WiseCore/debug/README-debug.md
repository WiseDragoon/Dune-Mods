## DEBUG BUILD

This is WiseCore with a diagnostic added (`Scripts/debug.lua`). It is the same WiseCore: it changes nothing in the game,
it only writes a log, `debug.log`, in this folder. To go back, install the normal WiseCore.

**This build (1.0.2) also contains the fix** for the problem the first debug build found: on your computer the game read a
build groups table without WiseCore's groups, so it refused every WiseCore piece with "Place a Sub-fief Console first"
even inside your base. WiseCore now keeps that table loaded and puts its groups back if they ever go missing.
The first thing to try is simple: load your world, hold the Storage Sorter in your base and place it. Then please
still send the logs (see the tests and files below), so we can see it worked.

It finds out why the build preview refuses a spot, for example "Place a Sub-fief Console first" inside your own base.
For every build preview it writes down what the game says (can it be placed, and the reason text) next to what decides it:

- the console the player is connected to (`m_ConnectedTotem`, the field that is empty when the game says no console),
- which console's land the game's own 3D claim test finds at the player, at the preview (five heights) and at the
  crosshair, and whether the player may use it,
- where every console in the world is, how many plots it has, and how far it is from the preview,
- WiseCore's own state (which pieces went into the build tables) and each previewed row's flags, a WiseCore row
  compared with the game row it was copied from,
- the build groups: the groups table the game reads, the one WiseCore edited, and which of WiseCore's groups the game's
  table lacks (`build groups:` lines),
- the build-category limits the game sends, every action result the game answers (with the result's name), every piece built,
- the game's own `DuneSandbox.log` lines about claims, consoles and building, copied in as they appear.

A line goes to `debug.log` on every change, and a heartbeat every 2 seconds (a full picture every 10) while a preview
is out. One-line summaries also go to `UE4SS.log`. `debug.log` is appended to, so a second game start does not erase the
first. It stops growing at 20 MB.

### Tests (about 15 minutes)

Install this build, start the game from the launcher and press Continue. Try not to restart the game between tests.

For every test: aim at the floor, hold the piece for about 5 seconds, press **F8** once while you hold it, then click to
place it. Write down what happened: placed, or the exact red message.
"Normal chest" = the Small Storage Container (Placeables tab). "WiseCore piece" = the Storage Sorter (WiseCore tab).

1. **Right after loading**, as soon as you can move, before walking anywhere: normal chest at your feet, F8; WiseCore piece, F8.
2. **The spot from the screenshot** (the floor next to your machines): normal chest, F8; WiseCore piece, F8.
3. **Next to your Sub-Fief Console** (a few meters from it): normal chest, F8; WiseCore piece, F8.
4. **Edge and other floors**: the far side or a corner of the base, and another floor level if you have one. At each:
   aim at a built floor, then at bare ground inside the base's land. Normal chest and WiseCore piece, F8 each time.
5. **The Sub-Fief Console itself** (Placeables tab): hold it inside the base, then outside. **Do not click.** F8 each time.
6. **Leave and come back**: walk well outside the base's land, away from every base (about 200 m). Normal chest and
   WiseCore piece, F8 each. Walk back in and stop just inside the land: both, F8 each. Walk to the spot from step 2: both, F8 each.
7. **Place for real**: where a piece shows no red message, place a normal chest, then pick it up again.
8. **Reload**: quit to the main menu, press Continue, and repeat steps 1 and 2.

### Files to send (after you quit the game)

Quit the game completely first, so the logs are written. Then collect:

1. **`debug.log`**: in the launcher's `Mods\WiseCore` folder.
2. **`UE4SS.log`**: in the launcher folder, next to `Mods` and `State`. Copy it before you start the game again:
   the game overwrites it at every start.
3. **`DuneSandbox.log`**: in `%LOCALAPPDATA%\DuneSandbox\Saved\Logs\` (paste that path into the Explorer address bar).
4. **Your notes**: for each test, whether it placed or the exact red message. One or two screenshots of the red message.

If a log is large, put the files in one zip.

### Reading the log

- `WORLD DUMP` lists WiseCore's pieces (found, applied), every console (`T1`, `T2`...) with its place and plots, whether
  the player may use it, and a line per row: `requiresTotem=true` is a normal placeable, `false` is a console itself.
- `SNAPSHOT [change]` is one full picture: the verdict and its reason text, the player, the preview, the crosshair, the
  connected console, and the claim test at the player, the preview and the crosshair.
- `build groups:` says whether the groups table the game reads is the one WiseCore edited and how many of its groups are
  missing from it. Anything but `the same table` and `0 group(s) missing` explains a refused piece.
- `MISMATCH` marks a preview where the game's connected console and its own claim test disagree.
- `NO PREVIEW` lines show the connected console and the claim test at the player while no preview is out.
- `USER MARK (F8)` is you pressing F8; `GAMELOG` lines are copied from the game's own log.
