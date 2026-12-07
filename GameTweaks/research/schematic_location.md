# The location rule for learning schematics in DuneSandbox-Win64-Shipping.exe

Static analysis (WiseCore's `research/re/relib.py`, `probe_strings.py`, `callers.py`, `disasm.py`: capstone, `.pdata`,
string and RIP-relative cross-references), 2026-12-07. Nothing was run in the game for this: the game was in use, so no
DevBridge call was made. The exe is the one of 2026-12-05: SHA-256
`73b43146b8e0762d14c3bb076447179803fc7c227f60360c2cc71afa9dfb6aa1`, preferred base 0x140000000. RVAs are relative to the
image base. The exe has no RTTI; functions are named from their strings and from what they do. **[proven]** is read from
the disassembly or from the reflection data; **[inferred]** is a reading of it.

The user, 2026-12-07: "in order to learn schematics the player needs to be in a watersealed place ... if those two
settings are set to nothing, I would like to be able to learn schematics anywhere". The text the game shows is in its
localization (the paks), not in the exe; its key is `UI/INVENTORY_CANT_CONSUME_SCHEMATIC_IN_LOCATION`.

## How it was found

`strings -a -n 5` of the exe (ASCII and UTF-16) gave: `EShelterState::Watersealed`, `UGameItemActionLearnRecipe`,
`ClientOnSchematicLearned`, `UI/INVENTORY_CANT_CONSUME_SCHEMATIC_IN_LOCATION`, and a console variable with its help text,
`AllowConsumeUniqueSchematicsInInvalidLocation` / "Allow and prohibit consuming unique schematics in an invalid
location.". `probe_strings.py` on the key string found its one initializer; the text object it makes has two references,
the initializer and the check below.

## The game's switch: a console variable

`AllowConsumeUniqueSchematicsInInvalidLocation`, registered by the static initializer **0x969fd0**: it calls the console
manager's vtable slot 8 (`+0x40`; the vehicle variables use slot 7, `+0x38`, register by reference to an int, so this is
presumably the bool reference **[inferred]**) with the name (UTF-16 0x97cf610), the variable at **0xc0f0f18** (`.data`,
start value **0**: off), the help text (0x97cf580) and flags 0 (not cheat, not read-only), and wraps the result in an
`FAutoConsoleVariableRef` (vtable 0x8b58a08): the object is at **0xc0f1750**, its `IConsoleVariable*` at **0xc0f1758**.

The variable at 0xc0f0f18 has **no reader at all** besides the initializer. The `IConsoleVariable*` (0xc0f1758) has **one
reader**: the decision below, which calls `GetBool()` through it (`mov rcx, [0xc0f1758]; mov rax, [rcx]; call [rax +
0x88]`, the slot below `GetInt`'s 0x90). So the value is read fresh on every check and nothing but the decision uses it:
a write through the console is seen by the next check, and by every caller of the decision. Nothing in the exe writes it
(its name string has one reference, the initializer). **[proven]**

## The check

| What | RVA | |
|---|---|---|
| The message's text object | global **0xc1134e8**, made by the initializer **0xa18440** | `UI/INVENTORY_CANT_CONSUME_SCHEMATIC_IN_LOCATION` |
| **The condition** | **0x405a310**, slot 100 of the vtable at 0x9976a88 (a secondary vtable at +0x70 = 0x9976db0, an `FText` at +0x78) | `(this, ctx) -> bool`. Needs the item's entity (`ctx+0x58`) to have a `TStatGroupData<FMultiSchematicStats>` and an `FGameItemStaticData` (their type-index getters, 0x35a05f0 and 0x2d68f60, hash those type names), takes two actors from `this`, **stores the message in `this+0x78`**, then asks the decision and **returns 1 ("blocked") when it says no**. The class's name is not known. |
| Two more callers of the decision | 0x4059390 (vtable 0x99766c0: the same shape, a sibling condition) and 0x39a9ef0 (vtable 0x97edd68, call at 0x39aa29f) | They call 0x3943f50 and use `!result` the same way; what they are was not followed **[inferred]**: other conditions or reasons shown for the same item. |
| **The decision** | **0x3943f50** `(stats*, player actor*) -> bool allowed` | below |

`UGameItemActionLearnRecipe` (the Learn action) and the schematic's `MultiSchematicStat` (`SchematicRecipes`,
`bIsDefaultSchematic`, `bIsUnique`, `bAutoConsumeIfUnique`, `RequiredContract`, ...) exist in the reflection data; which
class holds the condition above, and how the action gets to it, was not followed.

### The decision, 0x3943f50

```
if the player actor is not valid                   -> false (blocked)
local = 0x38fbae0(player)                          // a small struct made from the player's world; a byte of it at +5
if stats[0xa0] == 0                                -> true   // not restricted
if stats[0xa1] != 0                                -> true
if local[+5]  != 0                                 -> true
if player[0x2d3b] == 3 (Watersealed)
       and 0x31b32e0(player)                       -> true   // watersealed AND a location test, below
if 0x4b45490( 0x4b3c9b0( player[0x1cc8] ) )        -> true   // a second way in, not understood
return *(0xc0f1758)->GetBool()                              // the game's variable: false (0) unless something set it
```

- `player[0x2d3b]` is the character's **`m_ShelterState`** (`EShelterState`, a replicated property: the reflection data
  puts it at offset 0x2d3b), and `EShelterState` is Unsheltered 0, Sheltered 1, Enclosed 2, **Watersealed 3**.
  **[proven]**
- `0x31b32e0(player)` takes the player's location from its root component (+0x238), finds an actor there (0x32128d0:
  with the totems in this code, probably the base's console) and asks 0x31b3010 about the two **[inferred]**: watersealed
  *and* in a place the player may use. Not followed further.
- **What `stats[0xa0]` and `stats[0xa1]` are is not proven.** They are bytes in the schematic's `FMultiSchematicStats`
  stat group. The first test lets a schematic through when `stats[0xa0]` is 0, which with the variable's own name ("unique
  schematics") and its neighbours in the reflection data (`bIsUnique`, `bAutoConsumeIfUnique`) reads as: only a **unique**
  schematic that is not consumed on pickup is subject to the rule **[inferred]**. If that is right, an ordinary schematic
  was never restricted; this was not checked in game.
- `local[+5]`, `0x38fbae0` and the branch through `0x4b3c9b0` / `0x4b45490` (a flag at `+0x70` of something the player's
  component at `+0x1cc8` gives) were not understood. They are other ways the game lets a schematic be learned.
- **With the variable on, the decision returns true for any valid player**, whatever the other branches say, because it
  is the last branch before the return. The three callers use `!result`, so none of them blocks. **[proven]**

## The two death settings

The world's settings are the class `UserServerCustomSettings` (`/Script/DuneSandbox.UserServerCustomSettings`); its class
default, `Default__UserServerCustomSettings`, holds the loaded world's values (DragBuild and Storage Sorter read
`BuildingCostMultiplier` and `InventoryVolumeMultiplier` there). The user's world file
(`.../Saved/Cloud/PlayerClientStorage/FLS_retail/<id>/SOLO/ServerCustomSettings.ini`) reads, 2026-12-07:
`DropEquipmentOnDeath=None`, `SandwormConsequences=None` (and `PlayerDeathLootRule=DependsOnSecurityZone`).

| Setting in the menu | Property | Offset in the class | Type |
|---|---|---|---|
| "Dropped on death" | `DropEquipmentOnDeath` | 0xa4 | `EServerCustomEquipmentLossRule` |
| "Lost on sandworm death" | `SandwormConsequences` | 0xa8 | `EServerCustomEquipmentLossRule` |
| (who can loot your corpse) | `PlayerDeathLootRule` | 0xa9 | `EWhoCanLootPlayerCorpse`: not used |

Read from the reflection data (the property blocks at 0x9315bd0, 0x9315d60 and 0x9315e00; the enum functions they point
to, 0x4b59760 for both loss rules, make the enum whose parameter block is at 0xbd41408, and its package is
`/Script/DuneSandbox`). **[proven]**

`EServerCustomEquipmentLossRule` (the enumerators at 0x9ebcd40): **All 0, Backpack 1, Default 2, None 3**. The names the
engine keeps for them carry the enum's name (`EServerCustomEquipmentLossRule::None`). The menu's "Nothing" is None;
Default is the game's own choice for the difficulty and is not None. Also in the exe: `EServerCustomSetting::
DropEquipmentOnDeath` (32), `...::SandwormConsequences` (36), the menu entries `USettingsServerDropEquipmentOnDeathEntry`
and `USettingsServerSandwormConsequencesEntry`.

From Lua: `StaticFindObject('/Script/DuneSandbox.Default__UserServerCustomSettings').DropEquipmentOnDeath` is the number;
`StaticFindObject('/Script/DuneSandbox.EServerCustomEquipmentLossRule'):GetNameByValue(n):ToString()` is the name (UE4SS's
`UEnum:GetNameByValue`). The mod matches a name ending in `::None`: a value the list does not have comes back as a bare
`None`.

## What the mod does with it

`GameTweaks` 0.2.0 turns the variable on while the setting `SchematicsAnywhere` is on and both rules are None (by name),
and writes the game's own value back otherwise (also when the rules can't be read). See GameTweaks/README.

## Status (2026-12-07)

- **Proven (exe):** the variable, its registration, its one reader, the decision's branches, the shelter state's offset
  and values, the two settings' properties, offsets and enum.
- **Not seen live:** anything. In particular the console write taking on this variable (the same call took on the vehicle
  variables the same day: `UE4SS.log` `vehicle limit set: 20 (warning at 18)`), that `GetNameByValue` answers for this
  enum through UE4SS, and a unique schematic being learned outside a watersealed shelter with both rules at Nothing.
- **Not understood:** the flags `stats[0xa0]` / `stats[0xa1]` (so which schematics are restricted), the branch through
  `0x4b3c9b0`, `local[+5]`, and what the other two callers show.

## Re-checking after a patch

1. `tools/bridge.sh GameTweaks/research/probe_schematic_rules.lua` (read-only): the variable (0), the enum's names
   (None = 3) and the two rules' values and names. Not while the user is testing.
2. `python3 probe_strings.py AllowConsumeUniqueSchematicsInInvalidLocation` (in `WiseCore/research/re`) gives the
   initializer; the global its `FAutoConsoleVariableRef` is built in has the readers (scan its `+8` field with
   `rip_refs`): expect one, `0x3943f50` or its successor, ending in `call [rax + 0x88]`.
3. `python3 probe_strings.py UI/INVENTORY_CANT_CONSUME_SCHEMATIC_IN_LOCATION`: the initializer; the global it fills is read by
   the condition. Check the condition still calls the decision and returns `!result`.
4. The enum: `EServerCustomEquipmentLossRule::None` with `qword_refs` gives the enumerator entry (name pointer, value).
