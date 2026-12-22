# The Regis Tank: how the game hides it, and what bringing it back takes

Read live on 2026-12-22, game build 27483329, with `probe_regis_tank.lua` (read-only). "Tank mod" = CHOAM Tank (Solo) 1.1.0
by Zer0Dark, Nexus 130: read for its findings; its code is not to be copied. Built from this: Regis Tank 0.1.0 (the six parts), not tried in the game yet.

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
| Do it before `m_ItemNodeMap` is built, or add `DA_GRP_Tank` and `RCP_<recipe>` there too | not needed for showing; needed for buying: untested |
| Un-deprecate the rows, add the tag `Items.Holsters.Deployables.VehicleBase.TankChoam`, re-create the missing rows | done by the tank mod |
| Item rows early enough that the fabricator keeps the PSU and tread recipes | the tank mod was too late and gives the items; 0.1.0 adds the rows at the main menu (untested) |
| Clear `m_bIsDeprecated` on the tank class and on each tank as it is made | done by the tank mod |
| Disable the unlearn step (for characters that haven't passed it) | done by the tank mod |
| Two new nodes (`m_RecipeID` set) for flamethrower and shield | untested; no asset exists |
| The welder accepting the shield: `DT_VehicleSchematics` row `Tank` doesn't list it | the tank mod passes it off as TankBoost_7 |
| Names without "[DEPRECATED]" | untested |

In that test the entry showed the hull, chassis, cockpit and engine, and two parts without name or icon: the PSU and the treads,
the two whose item row is missing. So re-creating those rows should name them (inferred). Nothing was bought.

A save with a tank loaded without the mod loses the tank (tank mod's README).
