# Blood Tanks (1.0.0)

A buildable **Blood Tank** (WiseCore build tab, Storage section): a group of barrels that holds **100,000 ml of blood**.

- **Filling it:** look at a tank and open it like a blood purifier: its window is the purifier's own, with **Deposit**
  and **Deposit All**, taking blood from the blood sacks you carry.
- **Tanks add up:** a base's tanks are one pool, like its water storage. Every tank's window shows the base's total
  (two tanks: up to 200,000 ml), and one Deposit All in any of them fills them all.
- **Purifiers draw from them:** the base's Blood Purifiers and Improved Blood Purifiers are kept topped up from its
  tanks, so they keep turning blood into water while the tanks have any. A purifier that is switched on starts by
  itself when it gets blood (a purifier you switch off stays off).

Unlocked together with the Improved Blood Purifier; it costs what one does. It is in the build menu's Storage section
(0.2.3 and earlier: under Refineries, in the purifiers' build group; 0.2.4: only under All). 0.2.3 builds without No Placement Block on
floors: the placement box of 0.2.2 and earlier reached the floor, which blocked it. It needs no power and stores no water.
Needs **WiseCore** (1.0.0 or newer; the tank is a WiseCore piece) and the WPS launcher's UE4SS. Single-player. It no
longer needs NBS Core. **Updating from 0.2.x:** tanks placed with 0.2.x are NBS pieces; dismantle them before updating
(with NBS Core still installed; their blood is lost with them), then build them again.

Tested in game (0.2.0): the tank builds and opens the purifier's window (no power complaint), keeps its blood over a
save and reload, and feeds a purifier nearby. Its window shows the base's total (137,000 / 200,000 with two tanks); a
third tank raised the capacity to 300,000; 2,000 ml deposited in a new tank stayed in the pool when it was dismantled;
one Deposit All put 82,000 ml across tanks nearly full on their own. Updating from 0.1.0 keeps the blood (its tanks
held shares of the pool: they are added up once).

## Removing it

Remove it in the launcher. A world loaded without it (or without WiseCore) still loads: placed tanks come back as
Improved Blood Purifiers, their base (the game's own recovery). The pooled blood beyond a purifier's own 24,000 ml is
lost then.

## How it works (for modders)

- `WiseCore/pieces.lua`: the tank is the game's Improved Blood Purifier (`BloodWaterExtractorPlaceable`, building type
  `WC_BloodTank`) with the barrels
  model, its other parts emptied, and its own row in `DT_PlaceableBlood_Settings` with a conversion rate and
  efficiency of 0, so blood goes in and stays. No power, no water storage, no sandworm threat.
- `Scripts/main.lua`: every 2 seconds, per base: the pool is what the tanks hold (`m_CurrentAmount`; each holds the
  whole pool, so the game's save keeps it), plus what was deposited since; the purifiers are topped up from it; then
  every tank gets the pool and the base's capacity (`m_Capacity`; the purifier's own is 24,000). `converted.txt`
  lists the bases already moved from 0.1.0's shares.
  A purifier given blood that way stays idle until it starts, and the game starts it only on its own events (a
  deposit, switching it on), so the script starts the idle ones that are on: their native `TurnedOnStateChanged`,
  called as if just switched on, does it (retried at most every 30 s).
  A world load (back to the main menu and Continue, travelling) starts over from what the tanks hold then: the pool
  remembered from before could differ from what the game loaded (a save from earlier), and counting the difference
  once per tank would lose blood or make it (0.2.1 and earlier). Nothing runs while a world loads (UE4SS's
  `RegisterLoadMapPreHook` / `RegisterLoadMapPostHook`).
- `Scripts/blood.lua`: how blood moves, pure Lua; `lua5.4 BloodTanks/tests/blood_test.lua` checks it.
- Build: `BloodTanks/package.sh` (the tests, then ~/Downloads/Mods/Dune/BloodTanks.zip).
