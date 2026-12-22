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

Also there: TankBoost_6, TankInventory_6, TankDart_6 (deprecated rows, complete recipes, no node).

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
| A new node for the shield | made by 0.4.0, not tried in the game yet |
| The welder accepting the shield: `DT_VehicleSchematics` row `Tank` doesn't list it | 0.4.0 lists it, not tried in the game yet (the tank mod passes it off as TankBoost_7) |
| Names without "[DEPRECATED]" | **works** in 0.1.0 |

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
| m_BoostStart, m_BoostStop | Boost_Start, Boost_Stop | 0 / no event / 14 and 7 |
| m_ShieldActivated, m_ShieldDeactivated | Shield_Start, Shield_Stop | 0 / no event / no event |

Malfunction and Critical play nothing on any of the three. The tank's guns are shells too (`AK_WP_Vehicle_Tank_{Main,Side,Heavy_Dart}_Gun_Fire`).
0.2.0 gives the first five slots the Sandcrawler's events: **works in the game** (2026-12-22).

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
- **Recipe**: 13 T6RefinedResourceA, a placeholder. Left as it is: a real cost is the user's to choose.

## The game's removal list

`DA_ItemsAndRecipesToRemove` (1941 items, 463 recipes) names TankGenerator_6, TankLocomotion_6, TankChoamShield and VehicleShieldAbility. It does
not delete them when a world loads: the user's save, read from a copy on 2026-12-22 after several loads, has the power supply unit and the four
treads welded on. No SQL statement in the game's program uses the list either.
