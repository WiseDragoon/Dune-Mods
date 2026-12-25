# Live tests

Run the commands from the repository root. The character must be on foot with no window open.
`.claude/skills/test-mods/scripts/game.py '<lua>'` runs a chunk with the helpers of
`.claude/skills/test-mods/scripts/lib.lua` (position, move, piece, stand, lines, aim, press, window, closeWindow, confirmTravel). Between two
chunks nothing is kept except DevBridge's table `S`. Never send a chunk while a map is loading: watch the log.

## Contents
- Portals
- Vehicle repair and refuel
- Blood Tanks
- By hand: ATM, Storage Terminal, damage numbers, crafting counts
- Never exercised

## Portals (`portal_hop.py`)

Portals, their gates and names: `Mods/Portals/maps.txt` in the launcher, one `[map]` section each. Where each leads is
set by the user in game and changes, so read the mod's log line rather than assuming a route. The consoles of the map
you leave pay (10 Spice Residue a trip on foot).

Routes that have worked:
- Cancel only: `Survival_1 "Landing Pads" --across 3100` (free). That gate is in the air over the landing pad; 3100 cm
  across is where its far side has floor under it.
- Round trip: `Survival_1 Garage --confirm`, then `PolarCap_1 Garage --confirm` (about 25 s a leg).
- All three maps: `Survival_1 "Landing Pads" --across 3100 --confirm`, `DeepDesert_1 Base --confirm`,
  `PolarCap_1 Garage --confirm`.
- Same map: `Survival_1 "new base"` (to Da Rift).

Check after a confirmed trip that the character stands (`position()` twice, same height).

Vehicles through portals are not covered by the script.

## Vehicle repair and refuel (`vehicle_test.py`)

Needs a parked ornithopter in a base with a Storage Sorter and a Vehicle Service Crane, fuel cells in storage, and
Welding Wire for repairs. The mod serves a vehicle after someone sat in it or it moved, then it must stand still, empty,
and it leaves a tank that looked full alone.

In the air an ornithopter burns fuel very fast, so the script sits in the Scout, puts it at 900 m altitude and brings it
home as soon as the gauge reads 97 % or less, usually landing at about 65-85 %. That takes seconds instead of minutes
of idling. A full 2 s up there empties a Scout, so keep the gauge check. The flight runs as
a loop in the game, so it comes home even if the script dies. It moves the vehicle with the Portals mod's own
`vehicle.lua`, takes the falling speed away before coming down, and tries its exact spot first. The flight wears six
parts a little, and the repair rule spends one Welding Wire on each.

If the script stops with the character still in the ornithopter, look at the game before doing anything else.

Getting off from Lua takes two chunks: `ServerToggleVehicleSeatExitLocationCheck(true, false)`, a pause, then
`ServerExitVehicleSeat()`. The exit call alone does nothing. Ground vehicles are not covered.

**Guns** - `tools/bridge.sh StorageSorter/research/try_stock_ammo.lua` loads the guns of the parked vehicles with the mod's own code (it writes:
read its header first). For a gun the save has none of, make a vehicle that is not saved, outside the base's plots:
`cm:SpawnVehicleAt('Buggy', X, Y, Z, 0.0, 'T6_Combat', 0.0, '')` on a new `DuneCheatManager` (also `'OrnithopterLight'` with `'T6_Combat'`, and
`'Tank'` with `'T6_CombatDart'` or `'T6_CombatFire'`). Put its ammunition back in a storage, then `K2_DestroyActor` by its exact name; the
game lists it a while longer, at 0 0 0.

## Blood Tanks (`blood_test.py`)

Writes the tank's amount the way a Deposit does, waits for the mod, then writes the old amounts back. If it is
interrupted between the two, the next run says a test is already open: send `blood_test.lua` with
`local MODE = 'restore1'`, wait 4 s, then `'restore2'`.

## By hand

Adapted from steps that worked on 2026-12-22. Positions are this save's base on Hagga; for another piece, find it with `piece()` (any
spot nearby) and try `stand()` from sides 0, 90, 180, 270 until `lines()` shows its prompt.

**ATM** - the conversation opens, and Choose model opens its window:
```bash
.claude/skills/test-mods/scripts/game.py "local a = piece('WC_ATM', 127522, 50040, 7738) print(stand(a, 170, 90, 90))"
.claude/skills/test-mods/scripts/game.py "aim(piece('WC_ATM', 127522, 50040, 7738), 100)"
.claude/skills/test-mods/scripts/game.py "lines(piece('WC_ATM', 127522, 50040, 7738)).PetAnimalInteraction:OnCompleteInteraction()"   # Use
```
Choose model (F) is the prompt `StoragePlaceableQuickDepositInteraction`: it opens the window with the pictures of the nine models (since
ATM 1.1.0). Aim first, as above. Close with `closeWindow()`.

**Storage Terminal** - press `OpenPlaceableGUIMainInteraction` of `piece('WC_StorageTerminal', 128642, 51913, 7738)`.
The search box is the `W_TextInputSearchBar_C` in the header of the visible `W_PlaceableCircuitInventory_C`
(`SetInputFieldText(FText('...'))`). Closing returns what the terminal borrowed: check the `[StorageSorter]` lines.

**Damage numbers** - face a training dummy (`WC_TrainingDummy`) from about 1.5 m with a melee weapon out, then
`press('IA_WeaponAttack')` and count the `W_SingleDamageNumber_C` widgets before and after.

**Crafting counts from other bases** - with a crafting window open, load the mod's reader and compare:
`local req = assert(loadfile(ROOT .. 'tools/sorter_modules.lua'))(ROOT)` (ROOT: `GAME_ROOT` of `.claude/skills/test-mods/scripts/game.py`),
then `G.init(req('native'))`, `G.craftCacheCounts()` and `G.craftWindow()`. This world's cost multipliers are 0, so
bringing materials from other bases cannot be tested.

## Never exercised

Vehicles through portals, Trash Bin recycling, Quick Deposit, unloading a parked vehicle's cargo, the
Blood Tank's own window, a Model Viewer console (none built), Elevator rides, Better Building, Placement Snap, Game
Tweaks values and Improved Movement. Report them as not tested unless you do test them; when you do, add the steps
here.
