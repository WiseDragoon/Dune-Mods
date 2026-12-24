# The Regis Tank: how the game hides it, and what bringing it back takes

Read live on 2026-12-22, game build 27483329, with `probe_regis_tank.lua` (read-only). "Tank mod" = CHOAM Tank (Solo) 1.1.0
by Zer0Dark, Nexus 130: read for its findings; its code is not to be copied. Built from this: Regis Tank 0.1.0 (the six parts), which works in the game (2026-12-22).

## What hides it

1. **The tree doesn't list it.** `SDT_TechTreeCategories` row `Vehicles`, `m_SubCategories[6]` "Plastanium Products", `m_ItemNodes`
   (TMap<node asset, bool>) has 19 nodes, `DA_GRP_Sandcrawler=true` among them, and no `DA_GRP_Tank`. No row has a tank node.
   The running `TechKnowledgeSubsystem.m_ItemNodeMap` (1174 names) has none either.
2. **An upgrade step takes it away.** `DA_TechTreeUpgrades` upgrade 1 step 1 unlearns `DA_GRP_Tank` and refunds 60 intel. The
   user's character is at upgrade 4 of 4, so it should not run again there (inferred).
3. **The items are switched off.** The `_6` rows in `CDT_BaseItems` are `bIsDeprecated`, named "[DEPRECATED] Regis Tank ...", and lack
   the welder tag (a Sandcrawler part has `Items.Holsters.Deployables.VehicleBase.SandcrawlerCHOAM.<Part>`). Three have no row at
   all, only a `D_` copy.
4. **The vehicle is switched off** (tank mod, not read here: the class wasn't loaded): `BP_Tank_CHOAM` has `m_bIsDeprecated`, and
   the game destroys such a vehicle when the world loads.

The node assets are intact: `DA_GRP_Tank` (`m_GroupNodes`: 6 nodes) can be bought, is not blocked, and has the same costs as
the Sandcrawler's. The six recipes are complete and every ingredient is a live item.

## The eight parts

| Part | Item | Item row | Recipe | Tech node |
|---|---|---|---|---|
| Chassis | TankChassis_6 | deprecated | TankChassisRecipe | DA_REQ_T6TankChassis |
| Hull | TankHull_6 | deprecated | TankBodyRecipe | DA_REQ_T6TankBodyHull |
| Cockpit | TankHullFront_6 | deprecated | TankCockpitRecipe | DA_REQ_T6TankCockpitHull |
| Engine | TankEngine_6 | deprecated | TankEngine_Recipe | DA_REQ_T6TankEngine |
| Power Supply Unit | TankGenerator_6 | **missing** (D_ copy) | TankPSURecipe | DA_REQ_T6TankPSU |
| Tread | TankLocomotion_6 | **missing** (D_ copy) | TankTreadsRecipe | DA_REQ_T6TankTreads |
| Flamethrower | TankFire_6 | deprecated | T5_Vehicle_TankChoamFlamethrower_Recipe | **none** |
| Shield | TankChoamShield | **missing** (D_ copy) | T5_Vehicle(Ground)_TankShieldModule_Recipe, a stub (13 plastanium) | **none** |

Also there: TankBoost_6, TankInventory_6, TankDart_6 (deprecated rows, complete recipes, no node; next section).

### Dart gun, booster and storage (read from the game's files and tried in the running game, 2026-12-22; in the mod since 0.6.0)

| Part | Item | Goes in | Recipe | Ingredients |
|---|---|---|---|---|
| Dart cannon | TankDart_6 | `UtilitySlot2`, instead of the flamethrower | T5_Vehicle_TankChoamHeavyDartCannon_Recipe | T6RefinedResourceA 85, MelangeSpice 81, CobaltBar 67, OldImperialComponent1 54, T3MarksmanComponent 27, T4HarkSpiceSiloComponent2 23 |
| Booster | TankBoost_6 | `UtilitySlot1`, with the shield and the storage | ChoamTankBoostRecipe | T6RefinedResourceA 95, MelangeSpice 81, OldImperialComponent2 68, T6HoltzmanActuator 17 |
| Storage | TankInventory_6 | `UtilitySlot1` | ChoamTankInventoryRecipe | T6RefinedResourceA 85, CobaltBar 67, MelangeSpice 63, OldImperialComponent1 54 |

- **Dart cannon**: same case as the flamethrower (deprecated item row, no tech node). Its module has a model (`SK_CH_4MGC_UT_Gun`), animation
  (`AB_CH_4MGC_UT_MainGun`), wreck and icons of its own. Weapon: `DT_VehicleWeaponModules` row `TankDart_6` names `BP_TankDart_0_C`, frame
  `C4GC_MainTurret_Frame_1`: `m_DamageValue` 10 every 0.2 s, magazine 250, reload 5 s, 70 m effective, no explosion, falloff 1.0 to 0.5
  (`TankTurretDart_DamageFalloff`). Fires `HeavyAmmo` ("Heavy Darts", a live item).
  - **Works live**: takes the darts, reloads, fires. Until the first reload the display shows the ammunition of the gun used before.
  - **Damage**: every hit took 21.8 from the test soldier, against the gun's 10. The flamethrower's took 13.1 against its 6: the same 2.18, so
    the factor is not the gun's (the player's or the target's; not found which). The card shows the gun's own number.
    Since 0.6.2 the gun has 40 (the user: four times), which should make it about 87 a hit. **Works** (the user, 2026-12-22; the points of a hit not reported).
  - **Pink square**: its flash `NS_VFX_Veh_Tank_MGunMuzzleFlash_02` (this gun only) covers the view at each shot. It is the smoke: the sprite
    part `NE_VFX_Wpn_Smug_EjectionSteam_01001_1.NiagaraSpriteRendererProperties_0` was shipped with no `Material`, and the engine's stand-in is drawn.
    `NS_VFX_Wpn_ScoutRifle_Muzzle_01` has the same smoke with `MI_VFX_Wpn_MuzzleSmoke`. With that one set in the running game (2026-12-23) no picture
    of the flash has any pink, with every other part as the game has it. In the mod since 0.7.4.
    - 0.6.0 to 0.7.2 had `NS_VFX_Wpn_LMG_TrailHitscan_Muzzle_01` in its place: a hand-held gun's, which points to the side on a tank (the user,
      2026-12-23; seen in pictures of both at the tank's `MuzzleSocket`). The tank's own points forward.
    - 0.7.3 took the wrong part for the square, the mesh of `UpwardMeshBurst`, and gave it size 0: the square stayed (the user).
    - **Never set a renderer's `bIsEnabled`**: doing it live, with the effect in use, crashed the game within a second (2026-12-23 03:56 UTC, a
      background worker, no stack in the log). Probably the effect's list of parts, counted when it is loaded, no longer fits.
  - **Sound** (`WP_Vehicle_Tank_Heavy_Dart_Gun`): fire and reload are shells, the impact has 154 sounds. The smuggler rifle's for the two.
- **Booster**: `DT_VehicleBoostModules` row `TankBoost_6`: force 9,000,000 (buggy Mk6 2,000,000), max time 60, cooldown 2, curve
  `C_Boost_GroundVehicle_Tank`. Ability `BoostOneShotAbility`, a live item with the tag `Items.Abilities.Vehicle`. The game's description says
  "Sandbike Hull"; the mod says Tank Hull. The card's "Boost Rating" is on the buggy's scale and should read about 450 (worked out, not seen).
  - **Works live**, same start, key held from 0.5 s: 41, 79, 98 km/h after 1.5, 3 and 4 s, against 27, 51, 63 without. Twice each. The exhausts
    glow blue, nothing pink. Pressed again within about half a minute it did nothing; the icon counted down from about 55. How long one
    boost lasts was not measured.
  - **The cooldown** (the user wants none; replaced in 0.6.1; **works**, the user, 2026-12-22). All other ground vehicles' boosters give the driver
    `BoostAbility` (class `Vehicle_Boost_Held_Ability_C`), only TankBoost_0/6/7 give `BoostOneShotAbility`
    (`GA_Vehicle_Boost_OneShot_Ability_C`). Both come from `Vehicle_Boost_Base_Ability`, which holds the whole script: the boost runs while the
    key is held, or from press to press when the game's boost setting is on toggle. The one-shot class only adds the cooldown
    (`BP_WheeledVehicle_Boost_Cooldown`, 60 s, from the start of the boost) and another camera shake; the two item rows differ in the class and
    nothing else. So 0.6.1 puts `BoostAbility` in the row's `m_StaticData.AbilityItems[0].TemplateId` (both module tables). The stats card's
    boost type goes by that id too. The save keeps a vehicle's parts, not its abilities: a tank that has the booster gets the change.
  - Every boost weakens while it is held: the buggy's force goes from 0.75 to 0 in 60 s, the tank's from 1.5 to 1.0 in 15 s and, by its curve,
    on in a straight line, 0 at 45 s and below 0 after. Held past 45 s in the game it is fine (the user, 2026-12-22).
- **Storage**: 5 slots, volume 250 (buggy Mk6: 20 slots, 3000). **Works live**: seen on the tank's back, took 7 Cobalt Bars. Since 0.6.2 10 slots
  and 500 (the user: twice): `NumInventorySlots` and `m_MaxInventoryVolume` of the module row, both tables: **works** (the user, 2026-12-22). The save
  has the size of a vehicle's storage (`inventories.max_item_count`, `max_item_volume`), so one welded on before may keep the old size (not tried).
- **Taking the storage off empties the turret too** (the user on 0.6.0: ammo put in the turret is gone once the tank's inventory is taken off,
  and no loot bag is to be seen). The game's own code, read from the program (2026-12-23 UTC), for every vehicle: `DeleteVehicleModule`
  (0x144f9fbf0). A weapon that comes off drops its own ammo inventory (0x144d653a0). A part with storage slots calls 0x144d67c70 with NO
  inventory, and `FLootUtilities::DropInventory` (0x144878b10) then takes every inventory of the vehicle whose component has the byte at
  +0x1b1 set (by its neighbours `m_bIsLootable`; not proven) and that passes a second check (0x14473a350, not read). The buggy does the
  same with its launcher (the user tried it, 2026-12-22), so it is the game's own bug: the user wants it left alone.
  - In the save the contents went to a `BP_LootContainer` at the tank's place (5799 darts, then 1 dart), life 1200 s. The user, there, saw none:
    why it does not show is not known.
  - Possible fix, not tried: `m_bIsLootable` false on the vehicle's `AmmoInventory_<n>` components. A weapon taken off itself names its
    inventory and skips that check, so it should still drop its ammo.
- **Unique versions**: module and weapon rows for `TankDart_Unique_DmgIncrease_06`, `TankEngine_Unique_Accelerate_06` and
  `TankHull_Unique_ArmorIncrease_06`, with recipes and live schematic items, but no item row for the parts themselves.
  - How they differ from the normal ones, as shipped (files, 2026-12-22): **dart gun** 22 a shot instead of 10, at half the rate of fire (0.4 s
    instead of 0.2), so 55 a second instead of 50; 60 darts instead of 250, reload 1 s instead of 5, no heat; no flash, tracer or most impact
    effects. (With 0.6.2's x4 the normal one does 200 a second.) **Engine**: the curves `C_Tank_PowerSpeed_HighAcceleration` and
    `C_Tank_PowerSlope_Strong`, nothing else. **Hull**: same armor (1500) and durability, and `DmgM_Tank_Base` instead of `DmgM_Tank_Hull`, which
    stops less (darts 0.97 instead of 0.99, heavy darts 0.94 instead of 0.96; `DmgM_Tank_Weak` has 0.95 and 0.9). So as shipped it is worse
    than the normal hull. The Sandcrawler's armored hull has 2500 armor instead of 1500.
  - Where the schematics come from: **nowhere**. No loot table (1285 under `Systems/LootTables`) and no merchant (`DT_VendorTable`, 82) names
    them. The Sandcrawler's: tracks and spice container at `LandsraadVendor`, hull at `LandsraadVendor_Utilities`, engine only as loot
    (`DT_LootTable_Unique_T6_3`, `_T6_8`, `DT_LootTable_DD_Unique_CavePvE_W`).
  - Not at the Landsraad (the user, 2026-12-22). Others with unique vehicle schematics (`DT_VendorTable`), for Solari: `Vehicle_Default`
    (`OrnithopterLightLocomotion_Unique_Speed_5` 55,000, `OrnithopterMediumBoost_Unique_LessHeat_5` 220,000, one in stock each) and
    `Exchange_Replacement_Vendor` (the same boost, 105,000). `B1C4_PolarCap_Ice_Vendor` has the Mk6 unique generators, 4,500 to 7,500 of its
    own currency.
  - **In the mod since 0.7.0** (tried by the user, 2026-12-23: on sale, learned, crafted, right stats; the rest is under "Missing in 0.7.0") (the user, 2026-12-22: merchants, 300,000 Solari, no chests, no Landsraad).
    - Who sells from `Vehicle_Default`: `DA_NPCDialogues` gives each NPC its `VendorId`. Two have this one: `BeatrizLuna` (Arrakeen) and
      `KahramanReis` (Harko Village). `VehicleVendor` is an empty list and the name of a map marker, not theirs.
    - The offer: `SpecificItemsThatPlayerCanBuy`, key the schematic, `DataPerQualityLevel` {0 = price, 1 in stock, Solaris}, no
      `QualityLevelRange` (byte for byte what the list's own unique schematics have). The price field is multiplied with the item's
      `BaseBuyFromVendorPrice`, which is 1 for a schematic. The list restocks every 86,400 s counted from 1724666400, so at 10:00 UTC. A new
      offer is for sale at once: the save's `vendor_stock_state` shows the user bought all three before any restock (the "0 in stock" of
      their screenshot was after buying).
    - Restock without waiting: `DuneCheatManager:ResetVendorStockData()` (no arguments, 0x143645240) clears the player's purchase and cycle
      records in the save, for every vendor. Read in the code, never called: SpiceVendor had them on sale without it.
    - The schematic items were deprecated and had `Items.ExcludeFromPlayerBuyingFromVendor` (SpiceVendor had to take it off its resources). A
      row file can only add tags, so `Scripts/main.lua` overwrites it with `Items.ExcludeFromLootSystem`, which they have already and keep: no loot.
    - The part items are copies of the normal parts' rows, as the Sandcrawler's unique parts match its normal ones (name, texts, price and
      `Rarity.Rare` differ). The welder's list (`DT_VehicleSchematics`, `Tank`) lacked them. Their welding previews
      (`BP_Tank<Part>Placeable_Unique_...`) and the gun's class were shipped.
    - The gun's picture beside the ammunition (`W_WeaponStatus`, `WeaponStatusWidget.m_CurrentItemIcon`) is `DT_VehicleWeaponModules`,
      `m_WeaponModuleStats.WeaponHudIcon`, by the module of the turret seat (0x144e4bd90), drawn at the texture's own size (0x144597680). The normal gun
      has `T_UI_IconVehCH4MGCSideTurret_S`, the unique one `..._D` (256 px). Not the `WeaponIcon` of the frame rows, nor the item's icons.
    - Hull: `m_StaticData.ArmorValue` 2500 and `DmgM_Tank_Hull`. Dart turret: 88 a dart (x4, 220 a second against the normal gun's 200) and the
      normal gun's tracer. The normal gun's flash is in this turret's ammunition row, not its frame row:
      `TankDart_MainTurret_Unique_DmgIncrease_Ammo_06`, `StaticWeaponData.m_FireFX`. Its hits keep the two effects it has, blood and one puff for every surface, both old
      ones (`Effects/Weapons/Old`): the rest is a map, which a row file can't write.
  - **Missing in 0.7.0** (the user's test; causes from the files and the game's code; corrected in 0.7.1: welder list and names and the
    durability **work**, the user, 2026-12-23). An item needs more
    than its row in `CDT_BaseItems`:
    - `Systems/Items/DT_ItemTableBuildables`, `BuildableStats.BuildableType` (a plain name): the placeable the welder puts on for the item. No row,
      and the welder does not list the item. The three unique parts had none; their placeables (`Tank<Part>Placeable_Unique_...`) exist. A row
      file can't write a name, so WiseCore copies the normal part's row and `Scripts/main.lua` sets the name.
    - `CDT_PlaceableData` / `DT_PlaceableData_Vehicle`, `m_DisplayName`: the name in the welder, apart from the item's. Eleven of the tank's 14
      said "[DEPRECATED]" (not the shield, the plated hull and the dart turret).
    - `Systems/Items/DT_ItemTableWeapons`, `DeteriorationStats`: the durability. The unique engine had no row, the other two do.
    - The tech tree: unique recipes are entries on the page `Uniques` of `SDT_TechTreeCategories` (the Sandcrawler's in its last section), with 0
      for all three intel numbers.
    - "Show Stats" (Left Alt) on a schematic looks for the recipe's entry in `TechKnowledgeSubsystem.m_ItemNodeMap` and shows that entry's
      product. No entry, and the key does nothing: so the entry corrects the tree and the shop.
    - Still not found in the tree in 0.7.1 (the user), though the log has them on the page. Two reasons, from the code. A section is sorted by
      the window (0x144443b10): groups, then intel cost, then the displayed name, so they are spread over some 200 entries. And the search box
      looks only in `TechKnowledgeSubsystem.m_CachedSearchEntries`, built together with `m_ItemNodeMap` once per world load (0x144c402e0); on the
      first load after the game starts, the mod's entries came just after it. Never append to that list from Lua: its entries have a text the
      reflection does not show, left null, which would crash. In 0.7.2 the row file has WiseCore load the tree and `DA_GRP_Tank` at the main
      menu, so the entries are in before the world loads. The log shows it: "in the tech tree" before the world, then no names added.
    - **Why the user still did not see them in 0.7.2** (read in the running game and the code, 2026-12-23): they are on the page and in the search
      list, as **not learned**. The page draws a unique recipe that is not learned as a dark outline without a name, and the search (0x14446b500)
      leaves it out. Learned means: in the character's `TechKnowledgePlayerComponent.m_TechKnowledge.m_TechKnowledgeData` as `RCP_<recipe>` (the
      page's "89 / 201" is exactly that count). 0x144c1f7a0 writes it, only for a name in `m_ItemNodeMap`, when the recipe component says a recipe
      is new. `CraftingRecipesLibraryActorComponent:AddSchematic` (0x14393d690) says so only for a recipe the character does not know; for a known one
      it adds uses and nothing else. The user learned the three with 0.7.0, whose `teachNames` had only the optional parts' names. Nothing is
      written later, not at a load either.
    - Repair for such a character, **done for the user's, with their yes** (2026-12-23): `DuneCheatManager:LearnTechTreeItem('<recipe>')`
      (0x143632130), with the recipe's plain name (with `RCP_` in front it does nothing). It writes the record and adds 100 uses to the recipe
      (`m_KnownItemRecipes`, `m_NumberOfRecipeUses`), which were set back to 1. The three records were there right after.
    - The true or false of an entry on a page: false for all 446 of the game's on `Uniques`, so false for ours too. It only marks what the page
      of suggestions may list.

## Not in the mod: two guns and a grenade launcher (read from the game's files, 2026-12-23)

Weapons the developers left unfinished. None was tried. The user, 2026-12-23: no new parts for now, maybe in a later version.

The tank's part list has two optional slots and no more: `UtilitySlot1` on the back (inventory, boost; the mod adds the shield) and `UtilitySlot2`, the
turret (flamethrower, dart gun).

- **Repeater** (`TankChoamTurretRepeater`): a lighter dart gun for the **turret slot**: its row in `DT_VehicleWeaponModules` says turret weapon and has
  the dart gun's animation. It has the dart gun's model too. `C4GC_RepeaterTurret_Frame`: 4 damage every 0.08 s with light darts, reload 1 s, no flash. There: the weapon
  `BP_4MGC_TurretRepeater`, the recipe `T5_Vehicle_TankChoamLightDartRepeater_Recipe`, a deprecated schematic. Missing: a row in
  `DT_Tank_Modules`, an item, its name in the slot's list.
- **Side guns** (`SK_CH_4MGC_UT_SideTurret`, one model with two guns, `SideTurret_01` and `_02`): for the hull's sides, where the hull has a mount `SideTurret`
  that carries plates (`SM_CH_4MGC_UT_SideTurret_Placeholder`). `C4GC_SideTurret_Frame_1`: 25 damage every 0.3 s with heavy darts. **No slot**, no weapon,
  no part, no recipe. The two passenger seats are plain `PassengerSeatComponent`s, not weapon seats like the turret's. The game has free slot
  types (`UtilitySlot3` to `5`), whether the tank takes another slot is not known.
- **Grenade launcher** (`TankGrenadeAbility`, a vehicle ability like the boost, 4 s cooldown). There: `4MGC_Grenade_Ability`, its cooldown, recoil
  and sound cue, an icon, a deprecated item row. Missing: a part that gives it.

## The turret's hatch

The hull (`SK_CH_4MGC_Body`, animation `AB_CH_4MGC_Body`, both hulls) has the bones `Turret_Cap` and `Turret_Cap_Mechanic` and the animation
`A_CH_4MGC_Body_TurretCap_Open`, played while `m_bIsTurretPossessed` is true; its control rig turns the bone `Turret` by `m_TurretRotation`. Its native parent
`DuneVehicleTurretSeatAnimInstance` sets both each frame (0x142fe4080) from the turret in the module slot `m_TurretModuleType`, looked up again whenever it has
none (0x142fd6e70). The buggy's body has 8 there (`UtilitySlot2`), the tank's was left at 0, for which the look-up stops. So `m_VehicleTurret` was empty and
the hatch never opened (read in the running game, 2026-12-23). Setting the class's default to 8
(0.7.6) did not help: the class showed 8 and the user's hull still 0. A new object takes over only those defaults of its blueprint that differed from
the native class's when the blueprint was loaded, and this one did not. Set on the hull itself in the running game, the turret was found at once, the
lid rose 25 cm and swung, and the ring followed the gun; the user saw it open (2026-12-23). Since 0.7.7 the script sets it on each hull as the game
makes it. The two side doors follow their passenger seats.
The game does not run the animation of a tank that is off the screen: measure bones only with the tank in view.

## Looks: variants and colour swatches (read from the game's files and the running game, 2026-12-23)

- **Variants: none for the tank.** `DT_ItemTableCustomizations` has 425 rows and `DT_BaseItems_Customizations` 427; none names the tank. Every
  variant asset (`/Game/Dune/Systems/Customization/Vehicles/…`, `/Game/DLC/B1C3/Customization/Vehicles/…`) carries the tag of its vehicle:
  Sandbike, Buggy, Sandcrawler, Light, Medium and Transport Ornithopter. The tank's own meshes and materials exist in one look only (CHOAM), so
  there is no unfinished variant to bring back either.
- **How a variant is made:** `CustomizationVariantData` with `m_MeshData` (other models) and/or `m_MaterialData` (`CustomizationMaterialSwapData`:
  a list "this material -> that one"), an identifier, the vehicle's tag and a picture. The sandcrawler's Atreides, Harkonnen and Smuggler ones
  are material lists only.
  The sandbike's, the buggy's and the sandcrawler's Sandflies one bring their own models (the Harkonnen bike has wheels instead of treads).
- **Decided with the user (2026-12-23): no variants of our own.** A real variant needs new shapes, and the game has none to borrow: the only folder
  of tank models is `GroundCar/ChoamFaction/4Man`. `SM_Env_Prop_Atre_Monument_AtreidesTank_01` is scenery, a single piece about 2 m long, without
  separate parts.
- **Colour swatches: they should fit.** A vehicle's tag is built from its kind and its model (`0x144f23890`), for the tank
  `Customization.Vehicle.Ground.Tank`; the game has that tag, below `Customization.Vehicle.Ground` (asked with `MatchesTag`), which is what the 36
  ground swatches carry. The picker on a vehicle filters with that tag. The tank's materials are layered with tintable paint like the
  sandcrawler's, and the parked tank already has its own copies of them. The user
  has been using them on the tank (2026-12-23).
- The cosmetics screen (`DA_CustomizationCategoryVehicles`) lists seven vehicles, the tank is not among them.

## Bringing it back

| Step | Status |
|---|---|
| Add `DA_GRP_Tank=true` to the Vehicles / Plastanium `m_ItemNodes` | **works live** (`t5_tree_add_tank.lua`, 2026-12-22): the user sees it in the tree |
| Do it before `m_ItemNodeMap` is built, or add `DA_GRP_Tank` and `RCP_<recipe>` there too | done by 0.1.0: the tank can be learned |
| Un-deprecate the rows, add the tag `Items.Holsters.Deployables.VehicleBase.TankChoam`, re-create the missing rows | done by the tank mod |
| Item rows early enough that the fabricator keeps the PSU and tread recipes | **works** in 0.1.0, which adds the rows at the main menu (the tank mod was too late and gives the items) |
| Clear `m_bIsDeprecated` on the tank class and on each tank as it is made | done by the tank mod |
| Disable the unlearn step (for characters that haven't passed it) | done by the tank mod |
| A new node (`m_RecipeID` set) for the flamethrower | **works** in 0.3.0 |
| A new node for the shield | **works** in 0.4.0 |
| The welder accepting the shield: `DT_VehicleSchematics` row `Tank` doesn't list it | **works** in 0.4.0, which lists it (the tank mod passes it off as TankBoost_7) |
| Names without "[DEPRECATED]" | **works** in 0.1.0 |
| Descriptions without it, and stats cards | 0.5.0, not seen in the game yet (below) |
| The shield's key | 0.5.0; its code **works live** (2026-12-22, below) |

In that test the entry showed the hull, chassis, cockpit and engine, and two parts without name or icon: the PSU and the treads,
the two whose item row is missing. So re-creating those rows should name them (inferred). Nothing was bought.

A save with a tank loaded without the mod loses the tank (tank mod's README).

## The fabricator's category bar (read from the game's files, 2026-12-22)

`/Game/Dune/Systems/Crafting/DT_CraftingProductionTypes` gives each station its category list: its row `AdvancedVehicleFabricator` has
`/Game/Dune/GUI/Data/ItemCategories/DA_AdvVehiclesCategoryTree` (class `ItemCategoryTree`; the small Vehicle Fabricator has
`DA_VehiclesCategoryTree`). The bar follows the order of its list `SubCategories`: Sandbike, Buggy, Sandcrawler, LightOrnithopter, MediumOrnithopter,
TransportOrnithopter, Unique, Augment. `Categories/DA_Category_Tank` exists, with an icon (`T_UI_CatIconTank_D`), a name and a filter
(any of the tags `Items.Holsters.Deployables.VehicleBase.TankChoam` and `...VehicleExtra.TankChoam`), and none of the category lists has it. The asset also has a baked
`m_CategoriesHash`, whose use is unknown. 0.2.0 puts the tank after the Sandcrawler: **works in the game** (2026-12-22).

## Sound (read from the game's files, 2026-12-22)

`BP_TankBase.m_AudioEvents` has the same slots as `BP_HarvesterBase`'s (the Sandcrawler) and the buggy's, each filled with the tank's
own events (`.../VEH_Tank/VEH_Tank_CHO/AD_VEH_Tank_CHO_*`). Their sound banks are shells: the event plays a sound object that is not in
the bank. The 11 missing objects are in none of the 20,600 or so sound banks of the game, so the tank's sounds were never shipped.

| Slot | Event | Sounds in the bank: tank / Sandcrawler / buggy |
|---|---|---|
| m_EngineStart | Engine_Start | 8 of its own, two more missing / 30 / 80 |
| m_EngineStop | Engine_Stop | 0 / 11 / 12 |
| m_Engine | Tires | 0 / 5 / 35 |
| m_Impact | Collide | 0 / 15 / 30 |
| m_Destruction | Explode | 0 / 5 / 6 |
| m_BoostStart, m_BoostStop (the buggy's since 0.6.0) | Boost_Start, Boost_Stop | 0 / no event / 14 and 7 |
| m_ShieldActivated, m_ShieldDeactivated | Shield_Start, Shield_Stop | 0 / no event / no event |

Malfunction and Critical play nothing on any of the three. The tank's guns are shells too (`AK_WP_Vehicle_Tank_{Main,Side,Heavy_Dart}_Gun_Fire`).
0.2.0 gives the first five slots the Sandcrawler's events: **works in the game** (2026-12-22).

## Polar Cap, cold, boost and flame damage (read from the game's files, 2026-12-24)

The user on a voice call, 2026-12-24, with the first test build: power supply unit and flamethrower are okay, the boost reaches about 135 km/h and is
fine. The cold protection came after that (below).

- **Polar Cap**: a generator's module row (`CDT_BaseVehicleModules` and the vehicle's `DT_..._Modules`) has `m_StaticData.m_bPolarGrade`. It is on for
  the `<Vehicle>Generator_PolarCap_6` and `..._PolarCap_6_Unique` ("Coldstart") rows of the sandbike, treadwheel, buggy and the three
  ornithopters, and off for every other row of the 688. For the buggy, the light ornithopter and the treadwheel's unique one it is the only
  difference in the module row; the item rows differ in nothing that names the Polar Cap but their loot place. The program has the matching
  names `m_bHasPolarPSU`, `EVehiclePSUState::DisabledNotPolar`, the message `VehiclePowerUnitNotPolar`, and `HasPolarGradePSU`, a requirement
  for travel. No Sandcrawler row has it, not even `SandcrawlerGenerator_PolarCap_6_Unique`.
- **Cold** is another field of the module row: `m_StaticData.AddedColdProtection`, 35 on the insulated hulls and cockpits of the other vehicles
  (`..._Insulated_6`) and on two armored unique ones, 0 on every tank part. For most of them it is the only difference from the normal part.
  Now 35 on `TankHullFront_6`. The hull card has a line for it already (`BP_VehicleModuleColdProtection`).
  - It is for the whole vehicle (program, build 27483329): 0x144da8220 adds the field (+0x2e4) up over the parts, skipping some by a check on
    their condition (a broken part, inferred), and 0x144da8c37 keeps the sum in the vehicle's `m_CachedColdProtection` (+0x1584). The character's
    cold code (0x1437b464f) reads that sum from the vehicle, with no look at the seat. So one part is enough, and a second one would add to it.
  - **In the game** (2026-12-24, Polar Cap, the user in the tank; `read_cold.lua`): the tank's sum reads 35, the character's `ColdProtectionCurrent`
    (`DuneColdnessAttributeSet`) 65, the cold level rose from 6.4 to 8.9 of 100 in 16 s. On foot a minute later, same
    clothes: 30, and the level rose 4.4 in 16 s. So the 35 reaches the driver, and the cold builds up at a bit over half the speed.
    In the turret seat: 65 too. The cockpit's card and the vehicle's menu show 35; the player's own window shows 0 for every value while in a vehicle (the user), so only the probe tells.
- **Boost**: `m_GroundVehicleBoostForce` works as a plain push: measured on 2026-12-22, it added 14, 28 and 35 km/h after 1.5, 3 and 4 s. So twice
  the force should add about 70 km/h after 4 s (about 133 instead of 98). The tank's `m_EngineConfig.m_MaxSpeed` is 175; whether that caps a
  boosted tank is not known.
- **Flame damage**: `m_DamageValue` 6 every 0.15 s, 40 a second; the hand-held ones (`Choam_Flame_Frame_1`/`_2`, `Unique_Flame_Frame_1`/`_2`)
  25 to 40.75 every 0.26 s, 96 to 157 a second. Now 60, so 400 a second by the table.
  **Measured** (2026-12-24, `record_hits.lua`, the user's flame on a Training Dummy with its armor at 0): 213 hits of 43.6 in 10.46 s, one every
  0.049 s, 883 a second, and the burn's 15 about once a second. So each shot (0.15 s) comes as three hits, and together they are 130.8 = 60 x 2.18: ten
  times the 13.1 measured with 6 (the same 2.18). The numbers on screen show a third of a shot: 44, or 22 with the dummy's armor at 50 %. Why
  three was not looked up. One dummy, by the burn's ticks; the places of the hits were not recorded. The hand-held one: 106 every 0.26 s on a dummy, about
  410 a second (2026-12-23, armor not noted: 820 without armor if it was at 50 %). The burn it leaves is level 1 (hand-held: 5 and 6), 7.5 a second for 9 s
  (`CT_StatusEffectsCurveTable`, `Burn.Damage`): not changed. `m_ShieldDamageValue` is 0, as on every vehicle weapon, and 5.86 to 6.25 on the
  hand-held ones: not changed, what it does was not looked up.

## The flamethrower (read from the game's files, 2026-12-22)

Complete, except for what 0.3.0 adds. **Works in the game** (2026-12-22): learn, craft, weld, fill with gel, fire, sound.

- **Recipe** `T5_Vehicle_TankChoamFlamethrower_Recipe`: makes 1 `TankFire_6` in 20 s at the Advanced Vehicle Fabricator, from
  T6RefinedResourceA 85, MelangeSpice 81, CobaltBar 67, OldImperialComponent1 54, T3MarksmanComponent 27, T4HarkSpiceSiloComponent1 23.
- **Item** `TankFire_6`: deprecated, no tag. The game tags a vehicle's base parts `...VehicleBase.<Vehicle>` and its extras (launcher,
  boost, storage) `...VehicleExtra.<Vehicle>`; 0.3.0 gives it `Items.Holsters.Deployables.VehicleExtra.TankChoam`, which the tank's
  category also shows.
- **Module** `TankFire_6` (`DT_Tank_Modules`): slot `UtilitySlot2`, needs the hull. `DT_VehicleSchematics` row `Tank` accepts it there (or
  the dart cannon, `TankDart_6`; `UtilitySlot1` takes `TankInventory_6` or `TankBoost_6`). It brings a seat of its own, `TurretSeat`.
- **Weapon** `BP_ChoamTank_Flamethrower`: frame, barrel and ammo rows in `DT_WeaponsAndMods_Vehicle`; burns `Napalm` (Incendiary Gel).
- **Sounds**: row `WP_Vehicle_Tank_Flamethrower` of `/Game/Dune/Audio/DT_WeaponModAudio` names two events, and the sounds they play are in
  none of the 20,607 banks. 0.3.0 gives it the hand-held one's (`WP_Gun_FlameThrower`: Ignite and Shot_End, 24 and 11 sounds).
- **Tech node**: none. The game's vehicle weapons are nodes of their own, outside the vehicle's group (`DA_REQ_BuggyLauncher_6`: 40 intel,
  like the other extras; base parts cost 60). 0.3.0 makes a `TechTreeNodeDataRecipe` with `StaticConstructObject`, in the root set
  (`RF_MarkAsRootSet`), since nothing in the game's files refers to it.
- **Aim on slopes** (the user, 2026-12-22): the flame does not always go where the player aims; on built foundations it does. The control rig
  `SK_CH_4MGC_UT_Flamethrower_CtrlRig` turns the yaw and pitch bones by `TurretRotation` and `AimPitch` as given, with nothing for the
  body's tilt; the assault buggy's launcher and the tank's cannon have the same kind of rig and the same class,
  `DuneVehicleTurretAnimInstance`, whose C++ gives the two angles. So it fits the user's idea (angles meant for a level body) and is the
  game's own code. Not proven: whether `m_AimPitch` is measured from the world or from the body was not read.
  Measured (2026-12-22, a new tank with roll 8 and pitch 4, a soldier 15 m away, view on them): straight ahead 63 hits in
  8 s, 80 degrees to the left 33 in 3 s, 40 and 80 degrees to the right none. Another tank (roll 6, pitch 8): none at 80 to the right. The
  dart gun hits there on tanks with roll 8 and 9: its shots follow the view, not the nozzle (inferred).

- **Range**: row `TankChoam_Flamethrower_Frame` (`CDT_WeaponsAndMods`, what the game reads, and `DT_WeaponsAndMods_Vehicle`), struct
  `StaticWeaponData`: `m_MaximumRange` and `m_EffectiveRange` 2000 cm, `m_FlameRadius` 130, both aim assist ranges 2000. The hand-held ones
  reach 800 to 1400. The damage does not fade with distance (flat curve). The drawn flame's length and angle come from the range and the
  radius. 0.5.0: 5000 and 325, so the same angle. The user, in game: the range is fine.
- **Width** (the user: "it is like shooting bullets, if you don't aim precisely it does not hit"; read from the program,
  `LFlamethrowerUtils::DoFlameThrowerTraces` 0x143bbc530): the flame is a cone from the muzzle, half angle = atan(`m_FlameRadius` /
  `m_MaximumRange`). A capsule search finds the actors, and a target counts (0x143bbd210) when one of its points (a character's list of
  them, otherwise the actor's place), seen by a trace from the muzzle, lies inside that angle and the range. The body's own thickness does
  not help. The tank as made: 3.7 degrees, 33 cm to each side at 5 m, 65 cm at 10 m. Hand-held: 8.5 (120 / 800), the long-reaching ones 3.7
  (90 / 1400). 0.5.4: 5000 and 750, 8.5 degrees. `m_FlameIntimidationRadius` (100) makes a second cone, for frightening; it turned out to be the limit (next point).
  The drawn flame gets the same angle and length (`User.Cone Angle`, `User.Cone Length`, 0x1437e5210) each time the fire starts. Both read
  the weapon's own `StaticWeaponDataComponent` record, not the table. Writing 750 into the two tables of the running game changed nothing
  the user could see, though the tables read back 750: so the record had the old number still (not read: its entity was not found; it is
  not the tank's, the turret's or the part numbers'). 0.5.0's range, written at game start, did reach it. With 0.5.4 installed and the
  game started again, the user: "it is less precise than before, but the area still seems too small". So the record is made from the table as it
  is at game start. 0.5.5: 5000 and 1500, 16.7 degrees. The user: "50 cm at most".
- **What really limits who burns** (0.5.7; read from the program, then measured): the default search (`SetNarrowPhaseTracingType` 1, by the
  target's capsule, 0x143bd9b00) first drops every point of the target outside the cone that frightens (0x143bd8ae0), and only then tests
  the flame's own cone. That cone's half angle = atan(`m_FlameIntimidationRadius` / (`m_MaximumRange` + `m_FlameIntimidationRadius`)): the
  tank as made 2.7 degrees; with the range at 5000, 1.1. So 0.5.0 made it thinner, and `m_FlameRadius` changed nothing. The cone must cover the
  flame's: radius >= F * R / (R - F), 2143 for 5000 and 1500; 0.5.7 writes 2200 (17.0 degrees). People up to 72 m away can now be frightened.
  - Measured in the running game, 0.5.5, nine standing enemies in a row 15 m ahead (at 0, 1, 2, 3.5 and 5 m to each side), aiming at one:
    as the game is, two bursts (6.8 and 20.5 s) hurt only the one aimed at. With `SetNarrowPhaseTracingType` 0 (by body parts, 0x143bd9220, which
    has no such filter) everyone from 3.7 m left to 3.3 m right died and those at 4.8 and 5.2 m were unhurt: 16.7 degrees is 4.5 m.
  - Frame rate in that burst (Hitch Meter): 51 a second before, 5 from two seconds after the fire started until it stopped (48 s), then
    normal again. With one person burning: no slow frames.
  - 0.5.7 in the game, the same row: everyone from 3.7 m left to 3.4 m right burned from the first moment, those at 4.8 to 5.2 m did not.
  - The user on 0.5.7's width: "the area should be 3 enemies in that area, not more". 0.5.8: radius 500 at 5000 (5.7 degrees, 1.5 m to each side
    at 15 m, between the soldiers at 1 and at 2 m); the cone that frightens follows, 600 (6.1 degrees, up to 56 m).
    In the game, the same row, 8.9 s at the middle one: those at -0.9, +0.1 and +1.1 m burned from the first moment, those from 2.1 m on did
    not. The one at -1.9 m began after 6 s, when the one at +1.1 m had stopped losing health: the aim had moved to the left. 27 to 36 frames
    a second with the damage numbers shown.
  - The frame rate is the damage numbers', not the search's or the flame's (0.5.7, the game's own search setting): seven burning with the
    numbers shown 20, 7, then 5 a second (10.6 s); seven burning with them hidden (`ToggleOverheadDebugInfoAndDamageNumbers`) 46 to 49
    (3.3 s); three burning with them shown 27 to 31 (11.9 s). Not measured: how much of it is the game drawing them (three copies of each,
    see DamageNumbers) and how much is Damage Numbers' own hook, which runs for every number on every frame.
- **Without its rows the tank loses parts, in the save too** (2026-12-22): 0.5.6's row file used `math`, WiseCore gives a row file no globals, so
  the file failed and the game started with none of the mod's rows. Comparing the saves (`game.db`: 8 bytes, then zlib, then SQLite; table
  `vehicle_modules`): before 11 parts, after the load 6. Gone: chassis, both hulls, engine, flamethrower, whose rows exist in the game marked
  deprecated. Kept: power supply, treads and shield, whose rows only the mod makes ("requested row not in DataTable"). So starting without
  the mod does the same. The game copies the save to `game_prepatch.db` at each start, before it loads the world: that copy still had all 11.
  `tests/main_test.lua` now loads the row file with WiseCore's own loader.
  - The later check of each hit (`HitReg.FlameThrowerConeCheck`) allows 30 radians more: it never refuses. `HitReg.ToggleServerVerification`
    does not take a new value from the console.
- **Enemies for tests**: `DuneCheatManager:SpawnAi(name, count, brain, distance, height)` on a cheat manager made inside the player's controller
  (`StaticConstructObject`). Names are rows of `DT_NPCConfigs_Combat` / `_Debug`; `qyqwx` is "Debug Enemy Dummy", hostile, 1000 health. Brain
  `false` makes it stand still. It appears about 18 m plus the distance ahead, level with the vehicle, and falls through rock when the
  ground there is higher: give it height and move it at once with `K2_TeleportTo`. `K2_DestroyActor` removes it. `RespawnNPCs(cm)` restarts
  the spawn points of a camp.
- **Tanks for tests**: `DuneCheatManager:SpawnVehicleAt('Tank', X, Y, Z, yaw, template, 0.0, '')`; the 0.0 keeps it out of the save (checked).
  Templates, `DT_VehicleTemplates` row `Tank`: `T0`, `T6_CombatFire` (flamethrower, booster), `T6_CombatDart` (dart gun, storage).
  `AddItemToVehicleInventory(FName, n)` fills the vehicle the player sits in. Make a new cheat manager for each call: a kept one is garbage
  collected. `K2_DestroyActor` removes an empty tank without trouble (five times).
- **Keys without the player**: `DunePlayerInputSubsystem:InjectInputVectorForAction(action, {X,Y,Z}, {}, {})` on every frame: `IA_WeaponAttack`,
  `IA_GroundVehicleMovementDirectional`, `IA_VehicleAbilityPrimary` (Q). Seats: `ServerSwitchToVehicleSeatAtIndex(0 or 1)`, out with
  `ServerToggleVehicleSeatExitLocationCheck(true,false)`, then a second later `ServerExitVehicleSeat()`; in with `Portals/Scripts/seat.lua`.
- **A row edit in the running game** reaches only weapons made after it: read the table back, then make a new tank.

## Descriptions and stats cards (read from the game's files, 2026-12-22)

- `StaticData.LongDesc` has the "[DEPRECATED]" in the text itself. The shield's texts name entries that no string table has, and the ability's
  are an ornithopter engine's. 0.5.0 writes the game's text without the tag, and own texts for those two.
- The stats on an item's card come from `StaticData.InfoCard`, a hard reference to a `DA_Vehicle_Module_*` asset (in
  `/Game/Dune/GUI/Data/InfoCardData/Items/`), which says which stats to show. All the tank's rows have none; every other vehicle's part has one. 0.5.0
  gives them the other vehicles' (`card` in `rows.lua`). Values there are to show: fuel 375, chassis armor 1500 and durability 4500, engine
  power 23,000,000 (Sandcrawler 10,000,000, assault buggy 4,750,000), shield armor 200 and durability 135.

## The shield (read from the game's files, 2026-12-22)

What the game still has: the module `TankChoamShield` (`DT_Tank_Modules`, `CDT_BaseVehicleModules`: model, animation, driver ability
`VehicleShieldAbility`; its durability is 135, the other parts' 2250), its stats (`DT_VehicleShieldModules` -> `DA_VehicleShield`: energy 500,
recharge 10), and the recipe. What is missing, and what 0.4.0 does about it:

- **Item**: only `D_TankChoamShield`. A row `TankChoamShield` copied from it, with the shield's own rendered icon (the copy has the boost's).
- **Switch**: `DT_ItemTableVehicleAbilities` has `VehicleShieldAbility` (`BP_Vehicle_Shield_Toggle`), but the item table only has
  `D_VehicleShieldAbility`. Copied back with the tag `Items.Abilities.Vehicle`, which the game's live vehicle abilities read here have and this lacks.
- **Welder**: `DT_VehicleSchematics` row `Tank`, `m_CraftingSchematic.m_VehicleSlots` (a map of slots), `UtilitySlot1`, `m_ModuleList`:
  TankInventory_0/6/7 and TankBoost_0/6/7. The entries are `EVehicleModuleTemplateID`. That type, `EItemTemplateID` and `EItemCraftingRecipeId`
  have no fields of their own and the same parent type, whose field `Name` WiseCore and this mod already write on the other two. WiseCore's
  `ids` edit adds `TankChoamShield` there. (A module row's `m_StaticData.TemplateId` is empty in every row: copying it adds an empty entry.)
- **Sounds**: `AK_VEH_Tank_CHO_Shield_Start` and `_Stop` play objects that are in no bank. The personal shield's
  (`AD_GAD_Shields_Characters_Start`, `_Stop`) instead: the first starts two sounds, the second stops both.
- **Tech node**: none; made like the flamethrower's.
- **Recipe**: 13 T6RefinedResourceA and 500 water, a placeholder. Since 0.6.4 the user's price (2026-12-22), written by `Scripts/main.lua` into
  `DT_ItemsCraftingRecipes` (`Recipe.IngredientsPerQuality[1]`; the shield's row has that one grade). It is `HoltzmanShieldActiveDrain4_Recipe`
  (45 T6RefinedResourceA, 54 OldImperialComponent2, 33 CobaltBar, 17 T6HoltzmanActuator, 42 MelangeSpice, 830 water) times
  `TankPSURecipe` over `T6_PowerPack4_Recipe` (water 1050 / 410), as the user worked it out.

### Its key (read from the program and tried in the running game, 2026-12-22, build 27483329)

In 0.4.0 the key did nothing. The ability is granted and starts (`BP_Vehicle_Shield_Toggle_C`, input 0), and calls four functions of
`VehicleAbilitiesUtil`: a tap `ToggleShield`; a hold of one second `StartRechargeShield`, and on release `StopRechargeShield` and
`ActivateShield`. **All four are empty in this build**, and nothing gives a vehicle the record (component) the shield system works on. The rest is
there for vehicles too: with a record, `IsShieldActive` answers and the vehicle asks for its sounds (the one for going on was heard). `Scripts/shield.lua`
fills the four in:

- **Record**: `ShieldComponent_BlueprintAcessLibrary:FglAssign/Get/SetShieldComponent` (world object @0, entity id @8, record @16, result
  @0xD8, 0 = done). 0xC8 bytes: 0x18 a hash of the stats' type name (0xBC77D250), 0x20 the stats as made, 0x40 as they are now, 0xA8 a copy;
  0x60 the state (0 disabled: ignores every request, 1 ready, 2 on, 3 and 4 recharging). Stats, 8 floats: activation delay, deactivation delay,
  delay after aiming, share of damage taken, recharge seconds, recharge drain, most energy, energy. Two arrays (0x08, 0x70) must be empty
  when a record that was read is written back.
- **On and off**: writing the state does not tell the vehicle. The request a character makes does: `DuneCharacter:ServerToggleShield`, whose code
  is a jump through the character's function table (slot 0xC30) to code that marks the entity of the actor it is called on (id at +0xC8, an
  `Actor` field). The tank has no such function, so for the length of the call the UFunction's code address (+0xD8) is the character's own function.
  `shield.lua` checks both pieces of code first, and does nothing but log when they are not the known ones.
- **Recharging**: the system's own steps take characters only: a tank's 100 energy stayed 100 for 18 s, on or off. So the energy is added while
  the key is held, a tenth of the most per second, and `HandleOnShieldRechargingToggled` tells the vehicle. In the game: 100, 150, 212, 262.
- With no energy the game refuses to switch on.
- **When**: at the end of the frame (`ExecuteInGameThread`). The hook runs inside the key press, in the middle of a frame, and a request made
  there is lost: recorded with the user's own presses, one call per press, never on. Deferred, the same presses worked at once: on about
  0.25 s after the call. That it is the frame's middle that loses it is inferred. A hold with full energy ends recharging after 0.3 s:
  there is nothing to add.
- **What is seen** (0.5.0 showed nothing: the user saw no shield, and pictures with it on and off were the same). The tank's 11 shield shells do
  become visible, but their own material (`MI_VFX_Cmn_Shield`) draws nothing in its state 0, and nothing changes that state. The look is the
  component of the class in `m_ShieldVFXClass` (`BP_VFX_Cmn_HoltzmanShield_Component`, the characters' too). Only `OnRep_HasShield` makes it
  (program 0x144d89da0), which runs when a server sends the flag: never in singleplayer. It also tells the screen, which shows the key's icon. The
  mod calls it. The component puts one material over every mesh in its list `SKComponents` when the shield goes on, and takes it off again;
  by itself the list only has the chassis. The mod adds the hull's and cockpit's shells, the treads and the weapon. The treads' eight shells
  are attached to points `ShieldMesh01` to `08`, but sit at the tread's origin, inside the hull, so they are left out.
- The pink bar beside the key's icon is the player's spice level (the user). The vehicle display (`W_GroundVehicleHUD_C`) has a shield bar of its
  own, `m_ShieldBar`, shown for this tank and fed the right energy (`m_CachedCurrentShield`). See below for its number. That display
  has no `m_FuelBar` (nor a shield switcher): a probe that asked it for its name crashed the game on 2026-12-22.
- `m_AudioEvents` has nine shield sounds. Until 0.6.3 set: activated, deactivated, depleted (`AD_GAD_Shields_Characters_Break`). Empty: activate fail, hit,
  hit in melee, low, recharge start and stop. The game plays activated (field 0xda8) or deactivated (0xdb0) at each switch (0x144d7c120).
  The user heard activated (10 s) and not deactivated, which stops it and plays 1.4 s of its own; both are whole in the banks, and its
  volume settings are no lower. See "The sound of going off".
- **Damage**: the game never takes it from a vehicle's shield. The damage step (function 0x1439bc4c0; its log texts name each part) calls the
  shield's (0x1439a07f0), which leaves at once unless the target is a `DuneCharacter` (checks at 0x1439a0904). Recorded under fire with the
  shield on: 72 s, energy 500 throughout, parts losing up to 0.9%. So `shield.lua` (absorb) looks at the parts five times a second:
  `m_VehicleModules.m_Items` (`UniqueID`, `RelativeDurability`, `MaxDurability`: chassis 9000, two of 6750, eight of 4500, one of 270), gives
  back what they lost with `DuneCheatManager:SetVehicleModuleRelativeDurability` (the setter Storage Sorter repairs with; it works on the
  controller's pawn, so the tank stands in when the player is elsewhere), and takes the same points, times the record's share of damage
  taken (1), from the energy. A part that goes from anything to 0 between two looks stays wrecked. Recorded: 500 to 340 in 364 s, each part
  back at 1.0 within 0.3 s.
  **Running out** (the user, 0.5.3 installed, under fire from 22:28:37 UTC): the number went down, and the shield went off by itself at 0. After that the
  parts take the hits: 182.9 points lost in all, 197.4 twenty seconds later, so about 43 a minute, at which 500 points last some 11 minutes. Spread over parts
  of 4500 to 9000 points that is 0.2 to 1.1% each, which the manage window hardly shows; the shield part has 270 and was at 92%.
- **The number on the screen**: `W_GroundVehicleHUD_C.m_ShieldBar`. The game writes the right share into `m_Percentage` (its
  `SetValues`, 0x1445550d0), but the drawn one (`m_CurrentPercentage`, and the text) stood at 83% while the right one went from 0.814 to 0.796.
  `SetInitialValues(energy, most)` draws at once (seen: 83% to 77%), so the mod calls it when it changes the energy.
  Sitting down to drive draws it afresh as well (the user), because the game makes a new display each time: the bar read before a change of
  seats was gone after it. One search for the display takes 0.4 ms.
- **The look left on a tread** (the user, 0.5.2: the shield taken off the tank while on). The component takes the look (overlay material
  `ShieldDynamicMaterialInstance`) off only what is in its list then. Which of the two went wrong, the list or something putting the look back,
  is not known. The mod cleans every skeletal mesh that still has it, from the second look after the shield is off.
- **The sound of going off** is there but barely heard (the user), with the breaking shield's added. Candidates to try, all with their sounds in
  the banks: `AD_BAC_Pentashield_Off`, `AD_BAC_Pentashield_Destroy`, `AD_ENV_Ecolab_TheFacility_Tether_Shield_Button_Off`,
  `AD_ENV_Props_CargobayPentashield_PowerDown`.
  - Why (sound banks and program, 2026-12-22): the stopping and the breaking sound are made for a character. Full to 2 m, -6 dB at 5 m, silent at
    20 m (attenuation 495489822), and the tank's camera arm is 14 m (`TargetArmLength`, BP_TankBase), so about a fifth of it should be left (worked
    out; that the game listens from the camera is not checked).
  - It can be raised, not tried: `AkComponent:SetOutputBusVolume(x)` is a multiplier the program caps at 16 (0x1483f7f60), and
    `AkComponent:SetAttenuationScalingFactor(x)` stretches the distances. Both are for everything that component plays, so the sound needs one
    of its own (`AkGameplayStatics:SpawnAkComponentAtLocation`), or the engine gets louder too.
  - Live, 2026-12-22, on the user's tank: `PlayAudioEvent(tank, sound, tank.RootComponent)` leaves no AkComponent to turn up (none on the tank,
    `FindAllOf('AkComponent')` finds 0 a second after the sound starts), so the "five times louder" test played at normal volume. The view is
    14.9 m from the tank's centre and 0 m from `tank.m_Camera`; playing the sound on `m_Camera` is the other way tried.
  - Bug: `m_ShieldDepleted` is set on the class (Break) but empty on the user's tank, while activated and deactivated are filled on both. So the
    Break sound that `shield.lua` plays when the shield goes off has nothing to play. Why it is empty is not known (a guess: the game only
    copies to a tank the fields that its class file fills, and this one is empty there). `StaticFindObject` finds the sound by its path.
  - **0.6.3 plays Start, Stop and Break from `m_Camera`** (the user's choice, heard live), five times a second by what `IsShieldActive` says, so
    every way of going off ends the hum. The slots for on and off keep the tank's own silent events, or the game would play the sounds a
    second time. No package of the game refers to the three sounds (`retoc list --store`, all containers), so nothing keeps them loaded:
    the row file names them on the class, which WiseCore keeps loaded, in `m_ShieldHit`, `m_ShieldHitMeleed` and `m_ShieldDepleted`. All nine
    shield slots are plain object fields. The first two are for hits, which the game never gives a vehicle's shield (see Damage).

## The game's removal list

`DA_ItemsAndRecipesToRemove` (1941 items, 463 recipes) names TankGenerator_6, TankLocomotion_6, TankChoamShield and VehicleShieldAbility. It does
not delete them when a world loads: the user's save, read from a copy on 2026-12-22 after several loads, has the power supply unit and the four
treads welded on. No SQL statement in the game's program uses the list either.

### Which numbers on the cards are real (the user asked; read from the program and the files, 2026-12-22)

A card only lists lines; each line asks one function (0x144045b60) for a value by `EVehicleModuleInfoType`, and that reads the part's OWN rows
(module row, weapon row, power row). So armor, fuel, seats, slots, durability, ammunition, rate (60 / `m_FireRate`) and heat are the tank's.
What comes out wrong:

- **Flamethrower, Damage 0 and AOE Radius 0.0** (the user's picture): those lines read `StaticWeaponData.m_RadialDamageConfig` (`BaseDamage`,
  `OuterRadius` / 100), the explosion of a rocket. The flame's damage is `m_DamageValue` = 6 a hit, a hit every 0.15 s, plus a burn effect.
- **Engine, top speed**: the Sandcrawler card's line turns engine power into a speed on the Sandcrawler's scale (10 to 13 million -> 60 to 80), and the
  conversion (0x144049db0) is a straight line with no limits. The tank's 23 million should read about 147 (worked out, not seen).
- **Power unit, heat**: same, the Sandcrawler's scale (0.69 to 0.64 -> 1 to 10). The tank's 1.2 should read about -91 (worked out, not seen).

0.5.4 (`Scripts/cards.lua`): the three items get copies of their cards (`StaticConstructObject` with the game's card as template) with the wrong
line swapped for the Hull card's armor or seats line, and `m_RadialDamageConfig.BaseDamage` is set to `m_DamageValue`, which the flame does not
use (`m_bDealsRadialDamage` false, radius 0). Loaded in the running game (2026-12-22): the lines read back as meant and the game's own cards
are unchanged. The user, in game: "tooltips are good now".
