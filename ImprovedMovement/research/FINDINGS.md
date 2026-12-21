# Movement: vaulting investigation (2026-12-21, game build 27483329)

**Goal (user):** improve character movement. First milestone: when the player runs into something chest-high or lower
(a railing, a low wall), play an animation and go over it instead of stopping.

**Status:** vaulting is built as a prototype (`ImprovedMovement/`, 0.1.0) and works on the user's railing in game. How
it looks has not been judged by eye yet.

## What the game does today (tested live, the character driven from Lua)

Heights are above the player's feet, measured with line traces. Run speed 485 cm/s.

| Obstacle | Height | Running into it | Running and jumping |
|---|---|---|---|
| Atreides railing | 108 cm | stops | goes over: on top of the rail for about 0.1 s, then down the far side |
| Small container | 78 cm | stops or slides past | onto it, then walks off |
| Components container | about 100 cm | climbed up **once** by itself, then never again (below) | onto it and over |
| Half wall | 189 cm | stops | stops |

The jump rose 120.16 cm, exactly what `JumpZVelocity` 642 and `GravityScale` 1.75 give. Over 110 cm was not tested.

## Proven pieces

- **Press jump:** `DunePlayerInputSubsystem:InjectInputVectorForAction(IA_Jump, {X=1,Y=0,Z=0}, {}, {})`; the actions
  are in `/Game/Dune/Input/HumanoidMovement/` (`IA_Jump`, `IA_Climb`, `IA_Move`, `IA_Sprint`).
- **Walk the character:** `pawn:AddMovementInput(direction, 1, false)` every frame.
- **See the obstacle:** `LineTraceSingle` down every 5 cm ahead gives its height and depth (`probe15_profile.lua`).
- **Play an animation:** `anim:PlaySlotAnimationAsDynamicMontage(sequence, FName('FullBody'), blendIn, blendOut, rate,
  1, -1, startAt)`. The bones moved as the clip says (`probe09`, `probe12`). Nobody has judged by eye how it looks.
- **Place the capsule:** `DragBuild/Scripts/fly.lua` already sets the movement mode and location.

Never use `PlayAnimation` on the player's mesh: it would replace the animation Blueprint.

## The character

| What | Value |
|---|---|
| Pawn | `BP_DunePlayerCharacter_C` < `DunePlayerCharacter` < `DuneCharacter` < `Character` |
| Movement | `DuneCharacterMovementComponent` < `ClimbingCharacterMovementComponent` < `CharacterMovementComponent` |
| Animation | `AB_DAI_MasterHumanoid_C` (skeleton `SKEL_SK_Mannequin_Skeleton_Update`); climbing: `AB_Locomotion_Climbing_C` |
| Montage slots | `DefaultSlot`, `FullBody`, `UpperBody`, `EdgeClimbing`, `Transition`, `DefaultNoIK` and others |
| Capsule | radius 36 cm, height 184 cm |
| Step / jump | `MaxStepHeight` 45 cm; jump 120 cm |

So the band to vault is roughly 45 cm (above a step) to 135 cm (chest).

## The game's own mantle

The climbing component has a mantle (`EClimbingMode::MantlingTransition`); `DebugClimbing.UseAutoMantle`,
`EnableWallMantling`, `UseMantleHeightCheck` and `MantleRequireGroundToFinish` are all 1. Its animation is run by
`DuneLocomotionAnimInstance` (`m_bIsJumpMantle`, `m_MantleStartLocation`, `GetClimbJumpMantle`). No reflected function
starts a mantle (`probe02`, `probe11`).

**Seen live:** running into the components container with no button, the character went to movement mode 6/2
(climbing), rose and stood on top after 0.45 s (`trials/container_run.txt`). It did **not** happen again in 13 later
runs at the same container, also from the same start (`again_*`, `container_headon_*`). Cause unknown. Not it:
stamina, the climb key pressed before, `ExitClimbing`/`UnClimb`, the anim flag `m_bIsJumpMantle`, the cvar. Not ruled
out: the runs teleport the character, which real play does not. It never happened on the railing, the small container
or the half wall, so a vault should not depend on it.

The half wall was not climbed with an injected climb key either. That may not equal a real key press.

## Animations (from the asset registry: 18,166 sequences)

No sequence or montage is named vault, hurdle or jump-over. All on the player's skeleton, in
`/Game/Dune/Animations/Humans/Common/NoWeapon/`:

| Clip | Length | Root motion | Note |
|---|---|---|---|
| `A_Human_Climb_Mantle_Up_01` | 0.93 s | **yes** | moves the character itself (about 46 cm forward while walking) |
| `A_Human_Climb_Mantle_Up_01_Run`, `_Walk` | 1.5 s | no | |
| `A_Human_Climb_Mantle_Up_Fall_01_Idle`, `_Walk`, `_Run` | 1.5 s | `_Run` no | catching a ledge while falling |
| `A_Human_Slide_01_In/Loop/Out`, `A_Human_Climb_Hop_Up_A/B` | | no (`Slide_In`, `Hop_Up_A`) | possible pieces |

- The `_Run` clips are drawn around the **end** point: with the capsule already on top, the body starts about 80 cm
  back and well below. In `Up_01_Run`, from 0.1 to 0.3 s the hands are at the height of the capsule's feet, about 40 cm
  behind its centre.
- `Up_01` starts over the capsule, hands reaching up to about 130 cm just ahead (`probe12_anim_one.txt`). Its upward
  root motion is unmeasured (walking mode drops it).

## A new, custom vault animation

The game only opens asset containers signed with Funcom's key (`MODDING-NOTES.md`, "The game's paks are signed"). A
signature bypass could lift that: Nexus mod 140, downloaded 2026-12-21. Its `Binaries/Win64/dsound.dll` is **bitfix
0.1.0** by Truman Kilen (MIT); its `bitfix/universal.lua` is an adaptation for this game of LongerWarrior's template.
**Not installed, not tried.** Checked without running
it:

- Each of its 3 byte patterns matches exactly once in the 27483329 exe. They stop the game registering Funcom's key and
  let it read a standard `.pak` footer.
- The DLL imports no networking library. It was not compared with the author's own release.
- **As named it would likely not load under Proton** (Wine's own `dsound` wins without an override). Forced, it lacks
  the three DirectSound functions the game imports: it forwards `d3d9`, `d3d11` and `x3daudio1_7` only.
- **Renamed to `d3d9.dll`** it has both functions the game imports from `d3d9`, and Proton already asks for a native
  `d3d9` (`d3d9=n` in the running game). Untried.
- The launcher already copies a mod's `Paks/` into `Content/Paks/~wps/` (Dune-Launcher, `RuntimeSession.cs`).

Two cheap tests come first, neither needing the Unreal editor:

- **Does the DLL load?** Its strings name `bitfix.txt`, probably its log beside the exe.
- **Does an unsigned container mount?** Repack one existing game asset under a new path (for example with retoc) and
  `LoadAsset` it.

A new clip would then need, none of it tried:

1. The Unreal Engine 5.2 editor to import and cook the clip. Whether the Linux editor can cook for this Windows game is
   unconfirmed; the WPS Modder Kit uses the Windows editor.
2. A stand-in for the game's skeleton, same path and bones (exported with FModel or CUE4Parse and a `.usmap` from
   UE4SS `DumpUSMAP()`).
3. The animation itself, made in Blender or retargeted from a downloaded one (check its licence before publishing).
4. Packing it (UnrealPak or retoc). Loading and playing it is the same as for the game's clips.

**The biggest unknown is whether the game reads it.** The same engine version does not guarantee the same asset layout:
Funcom changed engine classes (`UStaticMesh.bLoadNaniteFallbackMeshGeometry`), and the WPS kit warns about
game-specific serialization. A clip cooked in a stock 5.2 editor could mount and still load wrong or crash the game.
Check then whether cooking with versioned properties avoids it.

Players of a published mod would need the bypass too.

## The prototype (live results, 2026-12-21)

`vault.lua` decides, `world.lua` traces (profile `Pawn`, about 0.03 ms per sweep), `main.lua` presses jump through
input injection and plays `A_Human_Climb_Mantle_Up_01` in `FullBody` with `SetRootMotionMode(IgnoreRootMotion)`.

- The atreides railing is 108 cm high and **55 cm deep** (`probe21`), not a thin bar.
- **The game's jump leaves the ground 0.16 to 0.22 s after the press**, 83 to 86 cm further at a run (one run: 99 cm).
  Pressed about 2.35 m before the face, six of six straight runs went over without touching (`tuned_*`, run before the
  change for slants).
- Ran over it too: from the other side, at 30 and 45 degrees, and with a 1.3 to 2.1 m run-up (the short and the 45
  degree runs brush the top and still end on the far side).
- A forward box sweep touches a slanted face with a corner first, so the top is looked for up to 42 cm past the hit.
- No vault at the half wall, the small chest, or the large chest head-on.
- A second railing section beside the large chest is vaulted when the character slides along the chest into it.

## Plan

1. **Look at it in game** and pick the clip, start point and speed.
2. **Taller, deeper and smoother** (hands on the obstacle, no standing on it, the large chests): move the capsule along
   a short scripted path instead of the jump.
3. **Untried:** drawn weapons, NPCs, moving floors (an elevator's rails), stamina at zero, `Character:Jump()` as a
   quicker take-off.

## Probes

`probe01`–`03`, `11` classes, members and values; `04`, `10` animation listing; `05`–`07`, `13` animation facts; `08`
player state; `09`, `12` play clips on the player; `14`, `15`, `19`, `21`, `22`, `23` find and measure obstacles; `16`, `17` input; `20`, `24`, `25` the
mod's own sweeps and decision.
`trial.sh` (with `probe18_trial.lua` and `summarize_trial.py`) drives one run at an obstacle; the logs are in `trials/` (not committed).
