# More Plots (1.2.1)

Single-player: a base can claim more than the game's 6 plots. The game allows the Sub-Fief Console's own plot plus 5
claimed with Staking Units, so a 2x3 at best. With this mod the limit is a setting, 6 to 49:

| Plots per base | Squarest base it allows |
|---|---|
| 6 (the game's) | 2x3 |
| 9 | 3x3 |
| **12 (default)** | 3x4 (or a 3x3 and three more) |
| 16 | 4x4 |
| 20 | 4x5 |
| 25 | 5x5 |
| 49 | 7x7 |

Every plot past the console's is still claimed with a Staking Unit, placed next to the base and left to finish its
claim (60 s in single-player, the game's own time), with all the game's checks (permissions, another base's land,
blocked areas, the server border...). Any shape of adjacent plots works, as in the game. The limit counts the console's
plot, as the game does: 12 means the console plus 11 Staking Units.

**Vertical Staking Units** go further too: 10 vertical levels per base unless changed (the game: 5), each level the
game's own step higher and deeper (below).

**Building limits keep growing** with the base (a setting, on unless changed): the game raises a base's limits for
each claim but stops at 6 claims; the mod continues each limit by the game's own step (below).

**The Polar Cap** has a limit of its own in the game: 1 plot (just the console's, no Staking Units). It has its own
setting, `MaxPlotsPolarCap` (1 to 49, **1 unless changed**: the game's), written over the game's value for that map the
same way. 4 means the console plus 3 Staking Units. The game's per-map table (`m_MaxLandclaimSegmentsPerMap`) is keyed by a map-id struct
(`EDuneMapId`, its name in `.Name`), written through `ForEach` and the value's `set` (read back live 2026-12-06: 1, set 4,
read 4). Never look an entry up by key from Lua (`Find`, `Contains`): both crash the game. Not yet seen: a Staking Unit
claimed on the Polar Cap with the mod's own write.

**How many bases** you can have is limited by the game too: 3 consoles on Hagga Basin, 1 on the Polar Cap (the Deep
Desert's 3 is left alone). `MaxBases` (Hagga Basin, 3 to 20) and `MaxBasesPolarCap` (1 to 20) raise them; **both are the
game's values unless changed**, and a setting never goes under the game's own. Each extra base is a Sub-Fief Console
placed as usual, with the game's other checks. The game's other limits (the world's piece caps) still apply to all
bases together. How it works: the game's `TotemsTotal` row (`DT_BuildableStructureComposedLimitsData`) holds the limit per
map and one per server (3), and the `Totem` category row of the building limits (3) caps the consoles themselves, counted across all maps. So when a setting is above the game's, the
mod sets the `Totem` row and the per-server number to the total of every map's limit (7 on Hagga Basin + 3 on the Polar Cap
+ the Deep Desert's 3 = 13); the maps' own values stay per map. The mod writes all three the same way as its other tables (the map's value through `ForEach` and `set`, the per-server number
through the row; both checked live 2026-12-06: written and read back through a fresh `FindRow`, then put back). Not yet seen: a
console placed past the game's limit with the mod's own write.

No NBS Core, WiseCore or new items needed. The mod never writes to the save: the game saves the plots you claim
itself.

## Vertical levels

Each Vertical Staking Unit raises a base's level by one, and each level is a height range around the console: the game
lists them in the console's row (`DT_DuneTotemData`, `Totem_Placeable`, levels 0 to 5) and allows a new level while it
is in that list. Each level adds 20.48 m above and 15.36 m below; the mod continues the list with the same step up to
the setting:

| Top level | Land reaches above the console | and below it |
|---|---|---|
| 5 (the game's) | 131 m | 100 m |
| **10 (default)** | 233 m | 177 m |
| 15 | 335 m | 253 m |
| 20 | 438 m | 330 m |

- Every level is claimed with a Vertical Staking Unit as in the game, with its checks (another base's land, blocked
  areas): a taller range can hit those sooner.
- Each level also counts as a claim for the building limits, as in the game (see below).
- **The Polar Cap** has its own vertical limit too (the game's map table says 3: level 0 counts, so 2 Vertical Staking Units).
  `MaxVerticalLevelsPolarCap` (2 to 20, **2 unless changed**: the game's) raises it, the same way as its plots; the
  list of levels above still ends at the setting for vertical levels per base, so that is the most it can reach.
- **Lowered, or the mod removed**: the game reads a base's height as `levels[min(level, last)]`, so a base above the
  list counts as the top one: its land stops at the top level's height, and pieces built higher or deeper are left
  outside it (they stay part of the base; nothing deletes them, but the game treats that space as outside its land,
  for building and anything else it checks there). The base's own level is a number in the save
  (`totems.landclaim_vertical_level`), written from the game's memory; the game clamps only when it reads the range,
  so the number should survive, and raising the setting again should bring the height back. **Not yet seen in game**:
  check it after a session without the mod (the number in the save should still be above 5).

## Building limits

A base's building limits per category grow with its **claims**, as the game counts them: its plots **plus its
vertical levels** (the console's vertical extensions, 0 to 5). The game's table goes from 1 to 6 claims and keeps the
6-claim limits past that, so a fully extended base (6 plots + 5 levels = 11 claims) gets no more than a 6-claim one.
With **Building limits keep growing** on, each claim past 6 adds the game's own last step again:

| Category | 1 claim | each claim adds | 6 claims (the game's top) | 11 claims | 17 claims (12 plots + 5 levels) |
|---|---|---|---|---|---|
| Building pieces | 2500 | 500 | 5000 | 7500 | 10500 |
| Decoration | 350 | 70 | 700 | 1050 | 1470 |
| Storage | 75 | 15 | 150 | 225 | 315 |
| Production | 40 | 8 | 80 | 120 | 168 |
| Doors | 35 | 7 | 70 | 105 | 147 |
| Light | 30 | 6 | 60 | 90 | 126 |
| Projections | 10 | 2 | 20 | 30 | 42 |
| Fireplace | 5 | 0 | 5 | 5 | 5 |

The table is written up to 69 claims (49 plots + 20 vertical levels). Fireplaces don't grow in the game either, and
the consoles' own limits (how many consoles) are left alone.

- **Your world's building limit multiplier applies on top**, as in the game: it multiplies whatever the table gives
  (`BuildingPieceLimitMultiplier` in the world's settings, `SOLO/ServerCustomSettings.ini`; 3.0 in the user's world,
  so 11 claims there means 22,500 building pieces).
- Since vertical levels count too, a base that already has them gets their steps at once: both of the user's bases
  (6 plots + 5 levels) went from the 6-claim limits to the 11-claim ones without a new plot.
- **The world-wide limits stay**: single-player also caps the whole world at 32,000 building pieces and 1,000
  placeables, all bases together (`Building.GlobalBuildingPieceLimit`, `Building.GlobalPlaceableLimit`). The
  multiplier does not apply to those.
- Off (or the mod removed): the game's own limits. **Nothing is deleted**: a base past a limit keeps its pieces, and
  only can't build more of that kind until it is under it.

## Removing it, or lowering the settings

**Bases keep every plot they claimed.** The game saves each claimed plot on its own (one row per plot in the save's
`landclaim_segments` table) and loads all of them back with no limit. Without the mod, or with a lower setting, a base
over the limit simply refuses new Staking Units ("maximum segments reached") until it is under it, which never happens
by itself: the game has no way to give up a single plot.

So the first 6 plots stay claimed, and so do the others, since the game allows them when it loads. Pieces built past
the game's building limits stay too (see above).

## Settings

In **Mod Settings** (the game's Settings page, with NckDotCom's Mod Settings installed), the launcher's gear, or
`mod.ini`. A change made in Mod Settings applies at once; one made in the launcher at the next game start.

| Setting | Default | Meaning |
|---|---|---|
| Plots per base | 12 | How many plots a base can claim, the console's own included (6 to 49). |
| Vertical levels per base | 10 | How many Vertical Staking Units a base can use (5 to 20; the game: 5). |
| Building limits keep growing | on | Each claim past 6 adds the game's own step to a base's building limits. |

## Other per-plot rules (the game's own, unchanged)

- **Claim time**: single-player uses one time for every Staking Unit (60 s). Multiplayer servers double it per plot
  (60 s to 30720 s) and use the last time past the 10th.
- **Taxes** per plot (a 6-entry table) are switched off in single-player (`TaxationSettings.m_bTaxationEnabled` is
  false).

## Multiplayer

Only where the game runs the world itself (single-player): the limits are checked where the world runs. On a server,
the server's own limits apply whatever this mod says.

## How it works

All of this was read in the game's code and checked live through the DevBridge (2026-12-02, build 26983797; the
details are in MODDING-NOTES, "Land claims (plots)", and `research/exe.md`):

- **The plot limit** is `UBuildingSettings.m_MaxNumLandclaimSegments`, a class default the game's config sets to 6
  (the code's own default is 25). `m_MaxLandclaimSegmentsPerMap` overrides it per map (only `PolarCap_1` = 1).
- The game reads it, from the class default, every time it checks a Staking Unit: when one is placed (the build
  preview: `UStakingUnitCanBePlaced`), and again when its claim completes. Both go through `CanExtendLandclaim` ->
  `IsInMaxLandclaimSegmentsRangeAllowed`, which allows a new plot while the base's plot count (the console's included)
  is under the limit. Nothing else in the game reads the limit, except a size estimate of the largest possible claim,
  which follows it.
- So the mod writes the setting into the class default at game start, and checks it every 2 s in case anything puts
  the game's value back. It never lowers the game's own value.
- Saving: a claimed plot is added to the save as it completes (`INSERT ... ON CONFLICT DO NOTHING`); plots are only
  removed with their console. Loading reads them all (`SELECT grid_location_x, grid_location_y FROM landclaim_segments
  WHERE totem_id = ?`), in the order they were claimed, and adds the console's own plot.
- **Building limits**: `DT_BuildableStructureCategoryData`, one row per category, `m_BuildableStructureLimitsOnServer`
  = { claims, max } entries. The game's check (`IsUnderBuildableStructureLimitForThisServer`) and its limit displays
  look the base's claims (`m_LandclaimData.m_Landclaims.Num()` + `FTotemComponent.m_VerticalRangeLevel`) up in the
  row itself (through a cache of row pointers: an edited row counts at once): the first entry with at least that
  many claims, else the last. Then the multiplier: `(int)(max x BuildingPieceLimitMultiplier)` plus an attribute bonus.
  The mod rewrites each growing row with the extra entries (UE4SS: `FindRow`, the array's `Empty()`, then one entry at
  a time), checks it every 2 s, writes the game's own entries back when the setting is turned off, and stops (with the
  game's row back) if a write ever reads back wrong.
- The log names each base and its plots whenever that changes (`[MorePlots] 2 bases: 6 plots at (1284, 509) m, ...`),
  and the building limits' and vertical levels' state when it changes.
- **Vertical levels**: `CanExtendLandclaimVertically` allows a new level while `next level < levels` of the console's
  row (checked for the build preview and again when the claim completes), plus a per-map cap
  (`m_MaxLandclaimVerticalLevelsPerMap`: only `PolarCap_1` = 3; no entry, no cap). The game finds the row through a
  cache of pointers to the table's own rows, so a longer list counts at once. The mod writes the console row's list
  (the same `FindRow` / `Empty()` / one entry at a time, here nested ranges: `{ m_VerticalRange = { LowerBound = {
  Type, Value }, UpperBound = { Type, Value } } }`), checks it every 2 s, and puts the game's list back when the
  setting goes back to 5 or a write reads back wrong.
- Cost: every 2 s, one property read, thirteen table rows read, and a listing of the consoles, well under 1 ms.

Files: `Scripts/main.lua` (the game's side), `Scripts/plots.lua` (the rules), `Scripts/mod_settings_link.lua` (shared,
unchanged). Tests: `lua5.4 MorePlots/tests/plots_test.lua`, `lua5.4 MorePlots/tests/main_test.lua` (a fake UE4SS and
game). Research probes: `research/` (DevBridge chunks; `probe_limits.lua` reads every value named here).

## Versions

- **1.2.1**: the total of bases over all maps is the sum of the maps' limits (1.2.0 stopped at the biggest one: with 3 + 5 bases and 7 on Hagga Basin, the game refused the 9th).
- **1.2.0**: base limits per map (Hagga Basin and Polar Cap), the game's values unless changed.
- **0.3.0**: vertical levels as a setting (5 to 20, 10 unless changed), by the game's own step; the bases in the log in
  order of position. Checked live: the longer list writes and reads back as the game's own (the bytes the game reads),
  and the game's cache holds the table's own rows.
- **0.2.0**: building limits keep growing past 6 claims, by the game's own steps (a setting, on); the world's
  multiplier on top. Checked live: the grown rows are the ones the game reads. Works in game (the user's second base:
  6 to 16 plots, 2026-12-02).
- **0.1.0** (packaged, never installed): the plot limit as a setting (6 to 49, 12 unless changed), applied at once
  from Mod Settings; the bases and their plots in the log.
