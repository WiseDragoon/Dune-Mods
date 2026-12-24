# Autoloot: what the game does when a body is looted (2026-12-24)

Researched for Game Tweaks 0.4.1, live through DevBridge (test enemies, `SpawnAi('oeuvb', ...)`) and in the exe of build
27483329. The code is `Scripts/autoloot.lua`.

## The kill

- `/Script/DuneSandbox.DamageableActorComponent:MulticastHandleDeath(InstigatorInfo, bIsDeath, bForceKeepInventoryOnDeath,
  DeathDefeatCausingDamageType, ShoulReportTelemetry)` runs on the victim's component when an enemy really dies. `InstigatorInfo`
  has two weak pointers, `m_Controller` and `m_Actor`.
- `m_Controller` is the player's controller for a kill on foot, with a grenade, and from a tank's turret. `m_Actor` is the character on
  foot and the `DuneVehicleTurret` from the turret. So compare the controller.
- A grenade kill from cover (thrown at 12 m, the character moved behind the base's walls before the blast): at the death
  `PlayerController:LineOfSightTo(body)` was false and the body 64 m away. The event named the player and the installed mod took the
  contents and the corpse.
- `MulticastHandleKill` runs on the killer's component, and was seen only for kills on foot.
- A downed enemy first gets `MulticastEnterDownButNotOutState` (health 0, `IsDead()` false; it can get up again) and
  `MulticastHandleDeath` only when it dies.
- A body lasts about 120 seconds (`GetLifeSpan()`).

## The contents

- The player does not loot the body's own `m_LootInventoryComponent`. They get a share of their own, `m_PerPlayerLootComponent`, which
  reaches the character's `m_PersonalLootContainerInventory` through `ServerSetCurrentLootComponent(share, location)`. It worked when
  `m_CurrentLootComponent` is the share afterwards. Calling it with nil closes the body and puts what is left back.
- `BP_TakeAllLootInNPCInteraction` moves that container to the backpack. On a body that was not opened it moves nothing.
- Opening is gated: 0x489ba70 calls 0x467fc00, which asks take all's `CanActivateInteraction` (0x46cb9a0) and its geometry test
  0x468e630 ("Not within angle. Required: %f Current: %f"). Seen live: 14.7 m away, facing the body: opened. The same body with the
  view 153 degrees off: refused. Turning the view, or widening `m_InteractionMaxAngleDegrees`, for the length of the call: still
  refused.
- A post hook on `/Script/DuneSandbox.Interaction:CanActivateInteraction` that returns true, registered for that one call, opens it:
  facing away at 14.6 m, and from inside the base at 62 m with no line of sight. The game asks once per opening.
- Two bodies opened in turn keep their own contents.
- Writing `m_MaxItemVolume = 1` into the backpack did not stop take all.
- Take all respects the backpack's volume, by the game's own key and through the mod alike. A Solari takes no volume, a Blade Part
  or a Plant Fiber 0.1. With 42 of 3,500 free (too little for a Corpse) everything went in. With 0.02 free only the Solari went in:
  the rest stayed in the body, the mod left the body, and the game's own key took the rest once there was room.

## The corpse

- `BP_PickupCorpseInteraction` puts a `Corpse` in the backpack and removes the body. What the body still carried goes into a
  `BP_LootContainer_C` where it lay (life about 240 s when new, about 120 s after another body's loot joined it). Seen by hand with the
  game's own key and through the mod: bags within reach of each other are merged.
- With no room for the corpse the game says "Backpack full" and puts the `Corpse` in a `BP_LootContainer_C` at the player's feet
  (life 0: it stays). By hand and through the mod alike; the mod's call still returns true.
- Its completion (0x46defb0) adds the item first (0x46ea610) and would return false and leave the body if that failed: never seen.
- Completing it from Lua skips the game's conditions: `m_TechTreeItemRequirement` of the class default (`BLD_Fremen_Deathstill_Patent`),
  looked up in the character's `m_TechKnowledgePlayerComponent.m_TechKnowledge.m_TechKnowledgeData` (`UnlockedState` 0: unlocked), and
  `m_bCanBePickedUp` in the enemy's row of `CDT_NPCConfigs` (`GetNpcConfigDTRowName()`).

## Building an interaction from Lua

`StaticConstructObject(class, character)`, then `m_Instigator = character`, `m_Target = body:GetCharacterStateInteractionComponent()`,
then `OnCompleteInteraction()`. It worked at 18 m, at 213 m and from the tank's seat. **Never call `CanActivateInteraction` on such an
object:** it reads the interface pointer at +0x130, which only the game's own prompt fills in.

## Not seen

- Who is named when a downed enemy bleeds out by itself.
- A character without the Deathstill's patent. Tested offline only.
- A backpack with all its slots used but volume left.
