# Model Viewer (0.4.6)

A single-player modding tool for Dune: Awakening: a console you build in your base that shows the game's models (its
24,000 static meshes and 2,400 skeletal ones: characters, vehicles, creatures) one at a time beside it, with the
game's own materials and lighting. Characters on the game's human skeleton play a standing idle. Use it to
pick models for mods: a WiseCore piece's `model.mesh` (or an NBS item's part) takes a model's path, and the viewer
saves those paths for you.

Needs **WiseCore** (1.1.2 or newer; the console is a WiseCore piece, and the shared Lua files the viewer reads are WiseCore's). It no longer needs NBS Core. **Updating from
0.3.x:** a viewer placed with 0.3.x is an NBS piece; dismantle it before updating (with NBS Core still installed).

## Using it

1. Build a **Model Viewer** (WiseCore build tab, Special) with room the way the build arrow points: the models
   appear there (the hand print faces the other way). Models are full size up to the preview size (by default
   3 x 3 building tiles, 15.36 m, and 2 walls high, 7.68 m); bigger ones are shown smaller, the same on every axis, and the title adds "(shown at 31%)".
2. Look at the console. Its title shows the model's place in the list, the search, its name, its folder and its real
   size in cm.
3. Browse:
   - **E** next model, **F** previous model.
   - **1 / 2**: the previous / next folder. **3 / 4**: ten models back / on. Number keys only act while you look at
     the console; your hotbar's 1-8 are off meanwhile.
4. Search: **hold F → Manage → General Settings** and rename the console (3 characters or more). Every word must be
   in the model's path, in any order and any case: `choam console`, `hark door`, `vehicles ornithopter`. Never renamed,
   the console shows every model.
5. **Hold E** saves the model's path and size to `picked.txt` in this mod's folder (the launcher keeps it when it
   updates the mod). In a WiseCore piece, `model = { mesh = '<path>' }` takes it (in an NBS item, a part's
   `StaticMesh = <path>`, `SkeletalMesh = <path>` for a skeletal one).

**Characters:** search `skeletal` to list every skeletal mesh, or narrow it: `skeletal bakedcois` (the game's baked
NPCs: named characters, civilians, soldiers), `skeletal staticcivilian`, `skeletal atreides`. The title marks a
character playing the idle `(character)`, and other skeletal models `(skeletal)`. A character you save (hold E) is
tagged `character` in `picked.txt`.

The model has no collision, so a big one cannot trap you; walk through it to see it from every side. A model that
cannot be loaded says "does not load". Models are shown with their own default materials, so some building pieces
look plainer than when built.

## Settings

In the **NBS Settings** menu (F10, with NBS Settings installed) or in **Mod Settings** (the game's Settings page,
with NckDotCom's Mod Settings installed), where changes apply at once and the model shown follows, or in the
launcher's gear (`mod.ini`), which applies at the next start.

| Setting | Default | Meaning |
|---|---|---|
| Preview width | 3 tiles | The widest model shown at full size, side to side as you face the console (a tile is 5.12 m). |
| Preview depth | 3 tiles | The deepest model shown at full size, towards you. |
| Preview height | 2 walls | The tallest model shown at full size (a wall is 3.84 m). |
| Distance from the console | 120 cm | From the console's middle to the nearest side of the model. |

## Notes

- The first time a viewer is in the world, the mod lists the models: a pause of about a quarter of a second, once.
- The model shown is never saved; it is made again when the world loads.
- Half of the models are map-specific pieces under `Dune/Maps`. Props and building pieces are under
  `Dune/Environment`, vehicles under `Dune/Vehicles`, and the DLC sets under `DLC/`.
- **Save safety:** a world loaded without this mod (or without WiseCore) still loads: a placed viewer comes back as a
  Small Storage Container, its base (the game's own recovery).

## How it works

- `WiseCore/pieces.lua`: the console is the game's Small Storage Container (renamable in General Settings), with the
  Forgotten Ecolab hand-scanner console model (its hand print facing the piece's -Y, away from the build arrow) and
  no slots: a `BP_SpiceSiloContainer_C`
  actor whose building type is `WC_ModelViewer`. 0.4.0's CHOAM exchange console had no build preview: another mod
  loads that model before WiseCore can.
- `Scripts/catalog.lua` (pure Lua): the model list, sorted by folder then name; the search; the steps; the scale
  that fits a model in the viewer's space; where it stands beside the console.
- `Scripts/game.lua`: the game's asset registry (`GetAssetsByClass` StaticMesh), the preview (a spawned
  `StaticMeshActor`, Movable, collision off), `LoadAsset` and mesh bounds, the console's prompt, the hotbar switch.
- Settings: `mod.ini`, annotated for the launcher, NBS Settings and Mod Settings; `Scripts/nbs_settings_client.lua` is NBS
  Settings' client, shipped unchanged as its header allows, and called once a second from the mod's own loop;
  WiseCore's `Scripts/shared/mod_settings_link.lua` (ours, `shared/` in the repository) lists the mod in Mod Settings through its public API.
- `Scripts/prompts.lua`: the prompt lines are borrowed native interactions with our texts, as in the Elevator mod
  (E Play Shigawire Reel, F the native Quick Deposit, hold E a vehicle's Enter Turret seat). Each mod only answers
  for its own pieces, so both can be installed.
- The number keys are UE4SS key binds that act only while the game asks for this console's prompt. Meanwhile the
  mod adds the game's own `RadialShortcutsBlacklist` input context, which switches the hotbar's keys off.
- Test: `lua5.4 ModelViewer/tests/viewer_test.lua` (from the repository root), 36 checks against a fake UE4SS,
  including null objects, which crash the real game if any UE4SS method touches them.

## History

- **0.1.0** (2026-11-27): the first version. The asset registry, model loading and bounds, and the listing time were
  checked in the game first; the viewer itself is offline-tested.
- **0.1.1**: models bigger than 3 x 3 tiles or 2 walls high are shown smaller (the user's limits); the title keeps
  the real size and adds the scale. Offline-tested; actor scaling not yet seen in game.
- **0.2.0**: settings for the preview size (width and depth in tiles, height in walls) and its distance from the
  console, in the launcher and in the NBS Settings menu (live).
- **0.4.5**: a changed title shows at once (the user, 2026-12-13: "everything seems to be working" in game). The console's title
  (the model's name and size) used to show a new model only after you looked away and back; WiseCore's `prompt_title.lua` now
  redraws it. The viewer ships no copy of `mod_settings_link.lua` any more: it reads it from WiseCore, which it now needs in
  version 1.1.2 or newer (`mod.json` said 0.2.2).
- **0.4.6**: the mod now looks for the game's Manage prompt only where a Model Viewer console is placed. Before, it looked
  every second in every map. In a map without a base (for example Arrakeen) that search can make the game stutter once a
  second, as it did with the Storage Sorter before version 1.9.2. Offline-tested.
