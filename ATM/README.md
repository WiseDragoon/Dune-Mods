# ATM (1.1.0)

**New in 1.1.0: you choose the ATM's model by its picture.** Press F, and a window shows a picture of each of the nine models: the seven
terminals, Urbano Montag and Velma Udec. Click one, and the ATM shows it. Before, F and holding E went through them one at a time. For example,
going from the Faction Console to the Smuggler Terminal took five presses of F; now it is one press and one click. The ATM now needs WiseCore
1.1.9 or newer.

**New in 1.0.3:** Urbano Montag and Velma Udec now speak. Each of them talks to you in their own banker conversation, with their own
voice, and their mouth moves with the words. Before, every ATM was silent. The seven terminals still are. The ATM now needs WiseCore
1.1.8 or newer, because the file that starts the conversation comes with WiseCore.

**New in 1.0.2:** the ATM no longer looks for the game's Manage window class in a map where no ATM stands. That class is only loaded
in a map with a base, so in a map such as Arrakeen or Smuggler's Run the lookup failed twice every second, about 28 milliseconds each
time, and in the Storage Sorter it showed as a stutter once a second. The ATM did the same lookup every second, so it now does it
only where an ATM stands. Nothing else changed.

**New in 1.0.1:** the ATM's title (its name and what it shows) changes on screen at once. Before, a new title appeared only after
you looked away and back. The file that does it is WiseCore's, so the ATM now needs WiseCore 1.1.2 or newer. Nothing else changed.

A buildable **ATM** that gives the bankers' options anywhere you build it: **deposit** Solaris, **withdraw** them (any
amount, in the game's own amount box, or all at once), and open your **bank storage** to put items in or take them out.
It is the bankers' own conversation (Urbano Montag's in Arrakeen, or Velma Udec's own at her ATM), so everything works
exactly as at a bank. Single-player.

- **E: Use ATM.** The bankers' menu opens where you stand: Deposit, Withdraw, "I just want to store some items.",
  Goodbye. The name above its lines is the ATM's. Urbano Montag and Velma Udec speak their lines with
  their own voices; the terminals are silent. An ATM has no small talk (the real bankers keep their "I would like to talk
  about something else.").
- **F: Choose model.** A window opens with a picture of each model, and a click on one shows it. They are: Faction Console, CHOAM Terminal, Harkonnen Terminals 1-3,
  Smuggler Terminal, Atreides Terminal, then Urbano Montag or Velma Udec standing there (animated). The title names the
  model for 10 seconds after a change. Each ATM keeps its model (in `models.txt`), also when you move it.
- **Hold F: Manage** (the game's): rename it in General Settings; the name shows in its title and its conversation.
  Unnamed, a terminal is "ATM" and a character goes by their own name.

Build it from the **WiseCore build tab, Storage section**. It costs **20 Aluminum Ingots and 10 Iron Ingots**. Its screen side
(the front of every terminal) is where you stand to use it. It has no storage of its own.

The build preview shows a Harkonnen terminal (WiseCore 0.1.2 or newer); once built, the ATM shows the Faction
Console (or the model you pick).
That terminal is the one the game never hums near: see "Quiet terminals" below.

## Quiet terminals

The game hums near six of these terminals (wherever they stand, it plays a loop within 5 m). Its loop also never
stopped once started: ATM 0.2.0 and earlier left a hum behind that went on after the ATM changed model or was
dismantled, until the world was loaded again. From 0.3.0 the ATM draws its terminal in a way that sound ignores, and
from 0.3.3 on an object of its own beside the ATM piece (0.3.0 to 0.3.2 hummed again: the base's Sub-Fief Console
copies what is drawn on the pieces of its base, in a way that sound does not ignore). A hum left by an older version
goes away the next time you load the world. The real terminals in the cities keep their sound.

Other mods' pieces can hum too: NBS Stash Must Flow's Atreides Stash Terminal does (its terminal model is one of the
six); the ATM can't change that.

**Updating to 0.4.0 (from NBS Core to WiseCore):** 0.4.0 is a WiseCore piece, no longer an NBS item. ATMs placed
with 0.3.x are NBS pieces: dismantle them *before* updating (with NBS Core still installed), then update, install
WiseCore and build them again from the WiseCore tab. Restart the game after installing (WiseCore adds its pieces at
game start).

Needs **WiseCore** (1.1.8 or newer; it puts the ATM in the build menu, and since 1.0.1 it also supplies the file that
redraws the ATM's title at once) and the WPS launcher's UE4SS. It no longer needs
NBS Core.

## If it won't open

The game itself has a weak spot: if a window opens in the very instant a conversation starts (say, you press E and
then Tab or B at once), the game's conversations get stuck, the bankers' and every other NPC's too, until the world is
loaded again. The ATM never starts while a window is open, and if a start fails it tells you so on screen. Load your
world again (main menu, Continue) to fix it. With the **Storage Sorter** installed, the ATM repairs that state itself
and opens on the same press (it uses the Sorter's native helper for one byte; UE4SS.log says so).

## Removing it

Dismantle every ATM, save, then remove the mod. A world loaded without it (or without WiseCore) still loads: each
placed ATM comes back as a Small Storage Container, its base (the game's own recovery), and stays one once saved.
Your Solaris and bank storage are the game's own and are not touched by removing it.

## How it works (for modders)

Found live on 2026-11-30 at the Arrakeen banker and at the player's base (MODDING-NOTES, "The bank"):

- A banker is an ordinary NPC (`BP_Baked_IdleCivilian_C`) whose `DialogueInteractionComponent` names the conversation
  `/Game/Dune/NPCs/Dialogue/Generated/DA_Dialogue_nf7w0`. Its nodes carry the work as dialogue events:
  `DepositSolarisEvent` / `WithdrawSolarisEvent` (the game's amount box, then `PlayerActionDepositSolaris` /
  `PlayerActionWithdrawSolaris` with `m_Value` and `m_TargetActor`), the "all" variants, and `OpenBankInventoryGuiEvent`
  (the loot window on the player's `PlayerBankInventory`).
- The game checks those actions against the conversation's speaker ("Npc is not valid", "Too far from Npc", "Not in a
  dialogue with a banker"): any speaker passes, as long as the player is in that conversation with it, near it. So the
  ATM starts the same conversation with its own speaker: `DialoguePlayerComponent:StartDialogueFromData(speaker,
  soft pointer)`, the soft pointer made in pure Lua with `KismetSystemLibrary:MakeSoftObjectPath` and
  `Conv_SoftObjPathToSoftObjRef`. Deposits, withdrawals and the storage all worked at the base.
- The speaker is a copy of the bankers' NPC class, spawned deferred with `AutoPossessAI` 0 (no AI), movement and
  collision off, standing in the ATM: hidden inside a terminal, or wearing the chosen character. With one of the game's
  NPCs as speaker the conversation plays in place; with any other actor the game plays it on a stage at the world
  origin (under the map) with a T-posed stand-in, and a plain engine `Character` is refused.
- The name over the conversation comes from the asset (`Dialogue.Name`), and so do its lines' voice and face animations
  (each `DialogueNode`'s `AudioEvent` and `Animation` soft pointers). There are two: `DA_Dialogue_nf7w0` (Urbano Montag; the
  terminals use it too) and `DA_Dialogue_smwql` (Velma Udec). For its conversation the ATM sets its own name, empties those
  pointers when it shows a terminal (kept as text with `Conv_SoftObjectReferenceToString`) and leaves the small talk reply out
  of the welcome line's `Links` (both nodes known by `ID` and `NodeId`, in `models.lua`, so a renumbered conversation is left
  alone). A copy's mouth only moves with `Mesh.bDisableMorphTarget` off (WiseCore's `talk.lua`). All of it goes back when the conversation ends, fails to start, or a world loads.
- The hum: the FcAudio plugin's ambient rules (`/Game/Dune/Audio/ProceduralEnvironmentRules/PE_*`, data assets
  listed by `BP_ProceduralEnvironmentSettings`) play a loop near visible static meshes of the models they list; they look
  at an actor's static mesh components once, when it appears, and the loop outlives the actor. The settings ignore a
  few component classes, `ControlPointMeshComponent` among them: the ATM's part (and build preview) is Harkonnen
  Terminal 2, the one terminal no rule lists, and once placed it becomes an invisible collision box. The chosen
  terminal is drawn by a `ControlPointMeshComponent` on a `StaticMeshActor` of the mod's beside the piece, as NBS
  draws its props: the base's Sub-Fief Console (`BP_Totem_C`) hangs plain copies of its pieces' mesh components on
  them after a load, and 0.3.2's view, on the piece, got a plain copy that hummed. `research/ambient_rules.lua` lists
  the rules that hit the ATM's models.
- The E line borrows `PetAnimalInteraction` (as the Elevator's call console does; 0.1.0 borrowed
  `PlayShigawireReelInteraction`).
- `Scripts/models.lua`: the models, their measured bounds (the prompt box and the characters' invisible cube), the
  front (+Y), each ATM's choice (tested by `tests/models_test.lua`). `Scripts/game.lua`: the game side.
  `Scripts/prompt.lua`: the prompt lines on borrowed native interactions. `Scripts/main.lua`: the loops.
  `tests/main_test.lua` runs all of it against a fake UE4SS and game. `research/`: the DevBridge probes.
- The piece: `WiseCore/pieces.lua` (0.4.0; NBS's `item.ini` before, kept as `research/nbs_item.ini.retired`). An ATM
  is a `BP_SpiceSiloContainer_C` (the Small Storage Container's class, shared with the game's containers) whose
  building type is `WC_ATM`; `Scripts/game.lua` only ever touches actors with that row. WiseCore gives it its cost,
  menu place, icon and the silent Harkonnen terminal as its model, and hides the container's crate body.
- Package: `ATM/package.sh` (runs the tests, then writes `~/Downloads/Mods/Dune/ATM.zip`).
