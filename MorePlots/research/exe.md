# The plot limit in DuneSandbox-Win64-Shipping.exe (build 26983797)

Static analysis only (WiseCore's `research/re/relib.py`: capstone, `.pdata`, string cross-references), 2026-12-02,
SHA-256 `d3433793a53359d0adb2f4402f1ae7f6633abe1253dfaef57516bac2e84c6d27`. RVAs are relative to the image base (in
memory under Wine: 0x6ffff05d0000 both days). The exe has no RTTI; functions are named from their own debug strings.

## Who reads the limit

`UBuildingSettings` (class default, from `GetDefault<UBuildingSettings>()`: `UBuildingSettings::StaticClass()` is
0x296c2f0, the class default object at `UClass+0x128`, created by 0x527fff0 when missing):

| Field | Offset | Value |
|---|---|---|
| `m_MaxNumLandclaimSegments` | 0xCAC | 6 from the game's config; **25** in the constructor (0x297b790: `mov dword [rdi+0xcac], 0x19`) |
| `m_MaxLandclaimSegmentsPerMap` | 0xCB0 | TMap<FName, int32>: `PolarCap_1` = 1 |
| `m_StakingUnitExtensionDefaultTimeInSingleplayer` | 0xDC8 | 60.0 |
| `m_StakingUnitExtensionDefaultTimes` | 0xDD0 | 10 floats, 60 to 30720 |

A scan of all of `.text` for the displacement 0xCAC (19 instructions in 15 functions; the others are stack slots, TLS
indexes and other classes' fields) leaves exactly two readers of the limit, and 0xCB0 has one:

- **0x3219230 `IsInMaxLandclaimSegmentsRangeAllowed(ctx, numSegments)`** (its own name is the debug string at
  0x958c700). `max = PerMap.Find(map name of ctx) ?: m_MaxNumLandclaimSegments`; allowed while `numSegments < max`.
  Else the result carries `UI/EXTEND_LANDCLAIM_FAILED_REASON_MAXIMUM_SEGMENTS_REACHED` (the FText global 0xc0c9910,
  built by 0x8dc260), or another reason when the map's max is 1.
  - Its only caller is **0x31fa1d0 `CanExtendLandclaim`** (debug string 0x958c6e8), which passes
    `totem->m_LandclaimSegmentsInfo.m_LandclaimSegmentsData.Num()` (totem +0xF38): the console's own plot included.
  - `CanExtendLandclaim`'s callers: 0x3194390, a vtable function (`StakingUnitCanBePlaced.cpp`: the build preview's
    check), and 0x32312d0 (checks, then adds the segment), which is called from 0x31c7ea0 (a vtable function in
    `StakingUnit.cpp`: the claim completing) and from 0x3628940 (the `ExtendLandclaim` cheat).
- **0x31924a0**, a totem virtual (vtable slot 588 at 0x95738b0): `(2r * max)^2 + (2r)^2`, the squared reach of the
  longest possible claim (r = the console row's `m_ClaimRadius`, cached at totem +0xF94). No reachable caller was
  found (the two `call [reg+0x1260]` sites are other classes').

So the class default is read on every check: writing it at run time takes effect at once (proven live: the write
reads back; the game's own checks were not exercised by the probe).

## The save

- Schema: `landclaim_segments (totem_id, grid_location_x, grid_location_y, PRIMARY KEY (all three))` plus
  `totems.landclaim_original_global_location_*` / `_yaw_rotation` (the grid's origin and turn).
- `FTotemDatabaseInterfaceSqlite::AddLandclaimSegment` (debug string 0xad7cee0, in 0x7d2aa40):
  `INSERT INTO landclaim_segments ... ON CONFLICT (...) DO NOTHING` (0xad42390), one row per claimed plot.
- `GetLandclaimSegments` (0xad7cdf0, in 0x7d41540): `SELECT grid_location_x, grid_location_y FROM landclaim_segments
  WHERE totem_id = ?1` (0xad41d80): no limit, no order clause (live: rows come back in claim order).
- No DELETE of a single segment exists; rows go with their console (`ON DELETE CASCADE`).
- The load path reads neither 0xCAC nor 0xCB0 (the two readers above are the only ones), so a base loads every saved
  plot whatever the limit.

## Building limits per base (MorePlots 0.2.0 grows them)

- **The table**: `DT_BuildableStructureCategoryData` rows, `m_BuildableStructureLimitsOnServer` (row +0x78),
  `{ m_TargetNumberOfLandclaims, m_MaximumNumberOfBuildables }` for 1 to 6 claims. The game holds it through
  `DataTablesSubsystem.m_BuildableStructureCategoryDataTable` (a soft pointer). The rows are found through a lazily built
  global cache (0xbc770a0, TMap<FName, row pointer>, built by 0x33e9760 `PopulateBuildableStructureCategoryDataCache`,
  looked up by 0x33d8480): live, its values are the data table's own row pointers, so a row edited in place is seen at
  once (proven 2026-12-02: rows rewritten from Lua to 64 entries, the cache's rows read 64).
- **The pick**: 0x320c720 `(row, claims)` returns the first entry with `claims <= target`, else **the last entry**
  (null only for an empty row). Its three callers: 0x32219e0 `IsUnderBuildableStructureLimitForThisServer` (the check:
  `count < max`), 0x34716c0 and 0x417a4b0 (limit displays). No other code reads the rows.
- **The claims** are plots + vertical level: in 0x3217e40 `IsUnderGlobalBuildableLimit`, the argument is
  `totem[+0xCB0]` (`m_LandclaimData.m_Landclaims.Num()`, one landclaim object per plot) + the first int of the totem's
  FGL `FTotemComponent` (`m_VerticalRangeLevel`; the type getter 0x2c64b30 hashes "struct FTotemComponent").
  0x31a1a50 is the same sum (plots + 0x31acd00, the vertical level), used by the display 0x34716c0 and by the
  extend-land-claim code. The console row (`DT_DuneTotemData` `Totem_Placeable`) has 6 vertical levels (0 to 5).
- **The multiplier**: 0x344f280 `(ctx, ?, max)`: on a server with an override (setting 0x31), the server's fixed value
  (0x2d); else `(int)(max x setting 0x2e)` (`BuildingPieceLimitMultiplier`, `SOLO/ServerCustomSettings.ini` in
  single-player); plus an attribute bonus (an object from vtable +0x1538, its attribute at +0x468). It never sees the
  category or the claims, so it applies to any entry the pick returns.
- **The world-wide caps** (single-player): 0x3224150 `IsUnderGlobalBuildableLimitInternal`, from the console variables
  `Building.GlobalBuildingPieceLimit` (32000) and `Building.GlobalPlaceableLimit` (1000). No multiplier.
  The only composed limit row is `TotemsTotal` (3 consoles).
- **Nothing deletes pieces over a limit**: the limits are only read by the check and the displays. The one deletion
  near land claims, "Deleting hard cap items above the limit" (0x3202270, via 0x3202160 / 0x3202530), removes *items*
  in inventories (a per-item hard cap), after 0x3211c80 / 0x320d190 list what stands in the claim; it runs in the
  totem's 0x318e3b0 (it binds `OnBuildingPersistenceFinishedLoading`) and when a claim is extended. It reads neither
  table.

## Vertical levels (MorePlots 0.3.0 adds them)

- **The cap** is the console row's level list: 0x31fc120 `CanExtendLandclaimVertically` takes the base's level (+ the
  pending vertical units), `next = level + 1`, calls 0x32198b0 `IsInMaxLandclaimVerticalLevelsAllowed` (only the
  per-map map `m_MaxLandclaimVerticalLevelsPerMap` @0xD00 of the building settings: `PolarCap_1` = 3; a map with no
  entry passes), then refuses with `UI/EXTEND_LANDCLAIM_VERTICALLY_FAILED_REASON_MAX_LEVEL` unless
  `0 <= next < levels.Num()` (levels from 0x31acf70 = `&row.m_VerticalRangeLevels`, row +0x18).
  0x3231680 (the vertical extend, from 0x31c86e0 in `StakingUnit.cpp` and the `ExtendLandclaimVertically` cheat
  0x3628be0) calls `CanExtendLandclaimVertically` again before raising the level.
- **The row**: 0x31acbd0 finds a console's `TotemDataRowBase` by its building type through
  `UBaseManagementDataTableUtils::PopulateCache` (0x31bbd90): FName -> a byte (the totem type) -> a global array
  (0xc0c74f8) of row pointers. Live: those are `DT_DuneTotemData`'s own rows (`Totem_Placeable` 6 levels,
  `TotemTemporary_Placeable` 0, `Totem_Small_Placeable` 1), so a row edited in place counts at once.
- **The levels**: `m_VerticalRangeLevels`, 16-byte `LandclaimVerticalRangeLevelData` = a `FloatRange` (lower bound
  type byte, value float, upper bound type byte, value float). `Totem_Placeable`: level k = -2304 - 1536 k ..
  2816 + 2048 k cm, bound types 0. Written from Lua as `{ m_VerticalRange = { LowerBound = { Type, Value },
  UpperBound = { Type, Value } } }` (checked byte by byte live, 2026-12-02).
- **Reading a base's range clamps**: 0x31acec0 `(totem, level)` and 0x31acf20 `(ctx, type, level)` return
  `&levels[min(level, Num - 1)]`. So a base whose level is past the list counts as the top level (mod removed).
- **The level** is the FGL `FTotemComponent.m_VerticalRangeLevel`, saved as `totems.landclaim_vertical_level` by an
  upsert of the whole row (`INSERT ... ON CONFLICT ("id") DO UPDATE SET landclaim_vertical_level = ...`, 0xad20010)
  from memory. No code clamping the stored level was found (only the readers clamp); not proven.
- The overlap checks for a taller range: 0x3203ba0 `DoesAnyVerticallyUpgradedLandclaimNotOverlapAnyOtherLandclaims`
  and 0x3204890 `...NotOverlapBlockingVolume` (they read the next level's range).

## Other per-plot tables
- **Claim time**: in 0x31c8710 `TryFindAndAssignTotemToExtend` (`StakingUnit.cpp`): single-player
  (0x3d42c30) takes 0xDC8; else index `segments + pending - 1` into 0xDD0, clamped to the last entry.
- **Taxes**: `TaxationSettings.m_CostMultiplierPerLandclaim` (6 entries); `m_bTaxationEnabled` (+0xB0) is false in
  single-player.
- `m_BaseBackupMaxExtensions` (0x955) / `m_BuildingBlueprintMaxExtensions` (0x954) are read only in
  `UInstancedBlueprintBuildingBrushComponent::PerformCanBePlaced_CheckCollisions` (0x326d790): the blueprint brush's
  collision margins, not plots.

## Re-checking after a patch

1. `tools/bridge.sh MorePlots/research/probe_limits.lua`: the values (6, the Polar Cap's 1, the tables).
2. With `WiseCore/research/re`: `python3 probe_strings.py UI/EXTEND_LANDCLAIM_FAILED_REASON_MAXIMUM_SEGMENTS_REACHED`
   gives the FText initializer; the global it builds has one other reference, in `IsInMaxLandclaimSegmentsRangeAllowed`.
   Check that it still reads the class default's limit field (`mov reg, [cdo + <offset of m_MaxNumLandclaimSegments>]`)
   and that a scan for that displacement finds no new reader (the load path in particular).
