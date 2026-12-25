# Movement: vaulting investigation (2026-12-21, game build 27483329)

**Goal (user):** improve character movement. First milestone: when the player runs into something chest-high or lower
(a railing, a low wall), play an animation and go over it instead of stopping.

**Status:** the first prototype (0.1.0, the game's jump plus a clip) worked in game. The user found the motion too wide
and high and the animation poor. The path is now a short scripted arc (below): offline tests pass, **not yet tried in
game**.

## The tight path (2026-12-21, evening)

The user's drawing: stay on the ground until close, go round the obstacle tightly, land right behind it. The jump cannot
do that (about 0.75 s in the air, 3.6 m at a run, about 6 m at a sprint of 790 cm/s). Now `main.lua` switches the
character's movement off (`MOVE_None`), places the capsule each frame without collision along `vault.at`, then restores
walking and the run speed. The arc starts 36 cm + 0.08 s of running before the obstacle, peaks 5 cm above it, covers
about 1.85 m of floor (3.2 m of path) and takes 0.6 s at a run, 0.45 s at a sprint. It is walked at an even pace along
its length (about 9 cm a frame at 60 fps): stepping it evenly forward instead snapped 45 cm up in the first frame.
Without collision, `vault.decide` itself refuses a low ceiling and anything close behind (to the far side of the landed
capsule). The height limit went from 115 to 130 cm. Unchecked in game: how it looks, the camera, the animation
blueprint while movement is off. Build for the user: `~/Downloads/Mods/Dune/dev/ImprovedMovement-0.1.1.zip`.

## The user's animation (`anim/motions/vaulting-test-1.fbx`, AI made)

- Binary FBX 7.7, **SMPL-H** skeleton (52 joints: `Pelvis`, `L_Hip`, ... fingers), Y up, cm, 30 fps, 90 frames (2.97 s).
- The action, about 0.8 to 2.2 s, is a **side vault**: torso tipped, left arm low, right arm up, legs swung to one side.
- Its path is exaggerated: the pelvis rises from 89 to 254 cm and travels 3.3 m. Use the poses and drive the path here
  (the left hand on the obstacle's top).

How to play it: see the decision in "A new, custom vault animation" below.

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

## Our own animations: the foundation

**The user (2026-12-21):** vaulting is only the first move; rolling, wall kicking and more are to follow on the same
foundation, and it has to play our own animations.

**Route:** real animation clips in a pak, played through the slot call already proven, which keeps the game's blending
and the outfit following. Posing a `PoseableMeshComponent` from Lua (the exe has `SetBoneTransformByName`,
`CopyPoseFromSkeletalComponent`, `SetLeaderPoseComponent`; untried) is the fallback if the containers cannot be changed.

Known (2026-12-21):

- The containers are IoStore (`.utoc` version 5), Oodle compressed, signed, **not encrypted**: no key is needed to
  unpack them.
- The mantle clip uses `ACLAnimBoneCompressionSettings` (plugin `ACLPlugin`); the engine's default codecs
  (`AnimCompress_PerTrackCompression`, `BitwiseCompressOnly`) are loaded too. Skeleton:
  `SKEL_SK_Mannequin_Skeleton_Update`.
- The mantle clip was not in memory between vaults: preload the clips and keep them referenced.

**Gate 1, does the game take a changed container?** No editor, no new animation. With
[retoc](https://github.com/trumank/retoc) v0.1.5 (it fetches the Oodle library itself): extract
`A_Human_Climb_Mantle_Up_01`, change only `SequenceLength` (0.9333), pack it as a `_P` override in `Paks/~mods`,
install the bypass as `d3d9.dll`, restart, read the length (do not play the clip).

**Gate 1 passed (2026-12-21 20:35).** The user installed the bypass as `dsound.dll` with
`WINEDLLOVERRIDES="dsound=n,b"` in Steam; `Binaries/Win64/bitfix.txt` shows the patches applied. With the test pack of
`gate1_build.py` in `Content/Paks/~mods` (retoc is in `~/Downloads/Mods/Dune/tools/retoc-0.1.5/`):

- the game's mantle clip read **0.9 s**: our `_P` override wins;
- our copy under `/Game/ImprovedMovement/` read **0.8 s**, with the game's skeleton resolved. `LoadAsset` does not find a
  package missing from the asset registry; `AssetRegistryHelpers:GetAsset` with PackageName and AssetName does
  (`gate1_registry.lua`).

The game's assets use **tagged properties** (their names are in the header).

**Gate 2, our own clip: passed (0.1.2, 2026-12-21).** At a sprint over the 108 cm railing the game plays it, the left hand on
the railing and the legs passing to the right; the user: "looking good". The launcher deploys a mod's `Paks/` to
`Content/Paks/~wps/NNNN-<folder>/` on Play. No Unreal editor: the animation data is
replaced inside a copy of a game clip.

- **The cooked clip after its properties:** object guid flag, 16 byte guid, strip flags, "compressed" int, raw size,
  `int32[]` track to bone map (360 tracks; 561 and 562 are the virtual bones root to foot), curve name count 0, byte
  count, bulk flag 0, the **ACL `compressed_tracks`** (version 10 = ACL 2.1.0, 30 fps, header flags `0x3f`, ours `0x3e`
  because it has no scaling), the bone codec name `AnimBoneCompressionCodec_ACL_0`, the curve codec path, curve byte
  count 0, the number of keys, an int 1.
- **A track equal to its default is left out of the block**, and the game keeps the character's own rest there. Ours use
  each bone's rest as default, as the game's clips do.
- **Skeleton:** 560 bones (UE mannequin names, many corrective bones), Z up, facing +Y, left +X.
- **`anim/`** (dev tools, not shipped): `build.py` makes `ImprovedMovement/Paks/` (kept out of git, holds game data) from
  the user's FBX and the installed game; `tools/package.sh` runs it. It needs retoc 0.1.5 and `acl_tool` (build
  `acl_tool.cpp` against ACL 2.1.0 and rtm `d7982f2b`; downloaded to `~/Downloads/Mods/Dune/tools/`). `vault_clip.py`
  cuts 0.7 to 2.1 s of the file, rolls the hips 45 degrees at the crest and pins the left hand to the obstacle's top.
- **Checked offline:** the block passes ACL's full check, decodes within 0.06 cm, and unpacks again from the built
  container with 43 keys, 1.4 s and the game's skeleton.
- **Clearance (bones, path of `vault.lua`):** legs clear 50 to 130 cm obstacles, except 15 cm into a 130 cm one at a run
  (1 cm into the 108 cm railing). The hand is 0 to 19 cm above the top, further off the lower the obstacle.

**0.1.3, the sprint** (the user on 0.1.2: a normal run is fine, a sprint too fast: start earlier, slow at the cusp,
resume). Up to the run speed (485) nothing changed. Faster, the vault starts further back (`SPRINT_LEAD`) with a flat
run-in before the same arc, takes the run's time (`vault.RUN`), and makes the run-in up by 0.34 of the vault: in at
about 800 cm/s, about 530 over the top. The arc was not spread over the longer way (the user rejected 0.1.0 as "too
open"), and the clip did not change (its hand is fitted to the arc at an even pace). The left toe comes 7 cm into a
108 cm railing for a moment at a sprint (1 cm at a run). The clip is now asked for while running, so a vault finds it
loaded. **A DevBridge reload cannot replace the running mod** (it has its own Lua state): install and restart.

**0.1.4, a sprint off a ledge** (the user: keep "no floor behind, no vault" for walking and running, but vault anyway at a
sprint). At `SPRINT` (550) or more the floor is not needed. The path is the level one, followed only to its crest
(`letGo`), where it is level and the capsule is above the obstacle; there the mod sets Falling with the sprint's speed
and the game does the rest, while the clip plays out. Letting go at the arc's end instead would dive beside the
obstacle and then lurch forward. Ran cleanly twice in the user's game.

**0.1.5, up onto deeper things** (the user: "bigger objects next, the player should be able to vault and continue
running on top of it"). What is too deep to go over is got up onto: the path is that over a 60 cm rail (`AS_DEEP`,
the one the clip's hand is fitted to) as far as its crest, then Walking with the run's speed while the clip plays out.
The depth limit used to be what kept vaults off stairs and slopes, so this one needs a rise the game cannot walk up
(46 cm) within 5 cm before the face. A rail run at on a slant measures deep as well, so below a sprint there must be
ground for `LOOK_PAST` (200 cm) past the face. On a flat top the clip's left toe goes up to 10 cm into the top as it
lands, more than 3 cm for about 0.13 s; no second clip for now, the user judges it in game. Why something ahead is
not vaulted is now logged. Ran in the user's game.

**0.1.6, the user's own clip for getting up** (`vaulting-test-not-over.fbx`, AI made: take off, left hand down, legs
tucked, crouch, running steps; its heights wander, so only its pelvis-to-foot distance is used). `anim/vault_clip.py`
has the two clips (`OVER`, `ONTO`); the side clip's compressed block is byte for byte the 0.1.5 one. The onto clip
maps vault part to source time by knots (the top at 0.54, the crouch hurried), keeps the pelvis at standing height up
to 0.3 and then lowers it until the lowest sole or knee is on the capsule's bottom. The hand is planted only 0.48 to
0.57, 44 cm left and 36 past the face, where the 53 cm arm reaches. Offline, on 50 to 130 cm boxes: nothing sinks into
the top, nothing cuts the front edge, the hand is 3 to 8 cm above its spot. The user: "it's too quick, I'd rather you
slow the character to make the animation look better than speed up the animation".

**0.1.7, the animation sets the pace up onto things** (the side vault over is unchanged). The onto clip is now source
0.5 to 2.3 s at its own speed (55 keys, 1.8 s). The character rises along the same path as before in 0.65 s
(`ONTO_RISE`, eased from 340 to 180 cm/s; more easing put a foot through the front edge of a 50 cm box), is let go
onto the top, and its speed is capped each frame to `ONTO_PACE` (the source's own travel: about 100 in the crouch, 300
with the steps) until the clip ends: steering and stopping stay, and leaving the ground ends the clip. About 190 cm on
top, so a shorter box is run off early. `ONTO_RATE` scales it all if it should be quicker. The game can add one
frame's acceleration (some 35 cm/s) on top of the cap; the log's "on top: N cm covered" line shows how much that is.
In game: about 243 cm covered where the clip shows 187.

**0.1.8, the middle** (the user on 0.1.7: "now it is too slow, can we get a middle point?"): `ONTO_RATE` 1.5, so 1.2 s
with the clip at 1.5 times its speed. The capsule's places at each key do not depend on the rate, so the clip and its
offline checks stand; the packed clips are unchanged.

**0.1.9, the user's second clip** (the user: "can you modify the animation so that the final part, where the character
is crouching and walking at the same time, is smoother? they should be able to get up with less feet movement", then
"or test ... vaulting-test-not-over-2.fbx"). The second file lands on one foot and takes one step into the run, so it
replaces the first; the first one's ending was not reshaped. Source 0.65 to 2.15 s (46 keys, 1.5 s) at `ONTO_RATE`
1.25, so still 1.2 s. Its heights are usable as they are (floor 0, box top 80), so the pelvis follows them, raised to a
93 cm box by the crest, and only after the landing (1.55 to 1.78 s) is the lowest sole put on the capsule's bottom.
The hand is down only 0.75 to 0.86 s: later the shoulder is out of its 53 cm reach. `ONTO_PACE` is the source's own
travel (290 to 300 cm/s in the air, about 200 landing, 245 stepping), about 250 cm on top. The speed cap now subtracts
the frame's own push (0.1.7 covered 243 cm where the clip showed 187). Offline: planted feet move within 15 cm; no
leg under a box of 50 to 130 cm on the way up; the hand is within 12 cm of the top of a 78 to 108 cm box at a run,
up to 30 cm over a 50 cm one and into a 130 cm one (more at a sprint).

**0.1.10, lower** (the user on 0.1.9: "the feet go too high up"): the source's jump put them 90 cm over the box. Over
the top the hips stay about 92 cm up instead of 128 (`HIPS`), and a foot above the top is brought
towards it, never much past 30 cm (`SKIM`), its leg straighter (`Edit.lower_foot`, the hand's two bone IK on the leg).
Offline: toes at most 38 cm over the top, no foot into it. Not tried in game.

**Next moves, in the user's order:** vaulting over longer (deeper) obstacles, then others; no rolling yet. Not tried in
game with our clip: other obstacle heights, the fallback.

**0.1.11, climbing half walls** (the user: "ok, they are still weird but let's move on. check out the two
half-wall-climbing animation files. the idea is to use them when running up to something of about half a wall high to
climb it"). So the get-up's feet are still "weird", parked, not solved.

- `half-wall-climbing-test.fbx` is used at a run, `half-wall-climbing-running-test.fbx` at a sprint. Both climb about
  as high as the game's half wall (189 cm, `probe14`); their heights drift by up to 1 m over the clip.
- `vault.decide` climbs what is above `MAX_HEIGHT` (130) up to `CLIMB_HEIGHT` (215), if its top is flat (a character's
  capsule or a barrel is not) and there is room to stand. In game half walls read 54 and 62 cm deep.
- The capsule's path (`CLIMBS`) leaps to 100 cm (sprint 140) under the top, 30 cm short of the face, then comes up over
  the edge to stand up to 30 cm in. Only the leap depends on the obstacle's height.
- The clips (`anim/vault_clip.py`, `Climb`): the body hangs from the source's left hand, both hands are pinned to the
  edge, knees and feet are kept out of the face. On top the hips follow a curve and the feet are planted where they will
  stand, as the source wanders and shuffles there; its long crouch is skipped with a blend. 1.55 and 1.75 s of clip at
  `CLIMB_RATE` 1.25.
- Offline: hands on the edge (8 cm off for a moment at a sprint), no joint more than 9 cm into the wall (a knee, as it
  comes over the edge), soles on the top once there, at walls of 140, 189 and 215 cm. Not tried in game.
- On top each foot goes straight to where it will stand, sideways too, and a nearly straight leg bends to its thigh's
  front (`shift_foot(knee_in_front=True)`): taking the knee's side from a straight leg threw it backwards for two keys.
- The clips were fitted to stand 15 cm in; the mod stands up to 30 cm in. That only moves the path once over the top, so
  no refit. Speed is `CLIMB_RATE` alone.

**0.1.12, a half wall with a roof on it** (the user: it would not climb it from the wall's side). Traced in game where
they stood: seen from the wall, an edge 174 cm high and 32 cm deep, then the roof's surface at 190. `climb()` took the
edge as the standing height, so the headroom sweep hit the roof's own slab: `no room above`. It now stands on the highest
surface under the standing spot that is less than a step (46 cm) above the edge; the hands take the edge (`lip`), and
the capsule takes the rest of the height only once over it.

**0.1.15, a thick roof** (the user: the climb did not work where they stood). Traced there: from the ground, the half
wall's edge at 188 cm, and the roof's surface at 241 from 46 cm in. A step of 46 or more was taken for something in the
way: `no room above`. A roof may now rise up to `ROOF` 65 cm behind the edge (the hands still take the edge, and it
stands on the roof itself), and `CLIMB_HEIGHT` went from 215 to 250, probed from 290. Two other sides of that roof have
no half wall under them.

## The signature bypass

The game only opens asset containers signed with Funcom's key (`MODDING-NOTES.md`, "The game's paks are signed"). A
signature bypass could lift that: Nexus mod 140, downloaded 2026-12-21. Its `Binaries/Win64/dsound.dll` is **bitfix
0.1.0** by Truman Kilen (MIT); its `bitfix/universal.lua` is an adaptation for this game of LongerWarrior's template.
**Installed by the user 2026-12-21** (below). Checked before, without running
it:

- Each of its 3 byte patterns matches exactly once in the 27483329 exe. They stop the game registering Funcom's key and
  let it read a standard `.pak` footer.
- The DLL imports no networking library. It was not compared with the author's own release.
- **As `dsound.dll` it loads only with `WINEDLLOVERRIDES="dsound=n,b"`** (the user's setup, working). The game imports
  `DSOUND.dll` by number (8, 11, 12), and in bitfix those numbers are `D3DPERF_QueryRepeatFrame`, `D3DPERF_SetRegion`
  and `DebugSetLevel`, so a DirectSound call would reach the wrong function. The game runs, so it does not call them at
  start. On a new crash or an audio or microphone fault, suspect this first.
- **Renamed to `d3d9.dll`** it has both functions the game imports from `d3d9`, and Proton already asks for a native
  `d3d9` (`d3d9=n` in the running game). Untried; it is the fix for the point above.
- The launcher already copies a mod's `Paks/` into `Content/Paks/~wps/` (Dune-Launcher, `RuntimeSession.cs`).

A new clip cooked in the editor would then need, none of it tried:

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

## The first prototype, with the jump (live results, 2026-12-21)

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

1. **Gate 1**: passed.
2. **Gate 2**: compress the converted side vault with ACL and put it in the game.
3. **Then** the next moves: the roll is built (`rolling.lua`, below), the wall kick is not.
4. **Untried:** drawn weapons, NPCs, moving floors (an elevator's rails).

## The roll (2026-12-22, working in game)

Asked for: a roll on two quick taps of crouch, further than the dodge, for the same stamina, with clips per direction.

**The game's dodge** (`probe26`): ability `GA_Dash`, movement mode 6/0 for about 0.29 s, up to 865 cm/s, about 305 cm
in all, 24 stamina (315 to 291), cooldown 0.5 s, melee immunity 1.0 s. Injecting `IA_Dodge` triggers it, also straight
after a double tap of crouch. With no real movement input it goes backwards (`AddMovementInput` only turns the
character). The yaw stays fixed during the dash. Crouch is a toggle (capsule half height 92 to 56).

**Making it longer** (`probe27`): writing `DashStats` on the ability instances changed nothing (306 cm against 309).
Setting `Velocity` after the dash with `GroundFriction`, `BrakingFriction` and `BrakingDecelerationWalking` at zero did:
540 cm with 400 cm/s for 0.6 s. The mod drives 500 to 300 cm/s until 0.85 s, about 490 cm by arithmetic; the log's
`roll over` line gives the real distance and turn.

**The keys**: `DunePlayerInputSubsystem:QueryKeysMappedToAction(IA_Crouch)` returns a Lua table of parameters, read as
`bound[i]:get().KeyName:ToString()`.

**Source motions**: Artificial Studio (`https://api.artificialstudio.ai/mcp`), tool `motion-3d`, model `hunyuan-motion`:
a text prompt (English, under 60 words, no objects) and a length of 0.5 to 12 s give an FBX, SMPL-H 52 joints, Y up,
facing +Z, 30 fps. 16 credits a generation; prompts are not kept by the service.

**All source motions** (the vault, climb and roll ones) are in `anim/motions/`, where `build.py` reads them; new ones are
downloaded there too. A download is about 17 MB, 14 MB of it an embedded picture the build does not read: empty it with
`python3 fbx.py motions/<file>.fbx` before committing (2.9 MB left, the built assets are the same). The generated roll
motions, each 3 s:

| File | From | Prompt |
| --- | --- | --- |
| `wall-kick.fbx` | `files.artificialstudio.ai/27da3789-c1bf-436d-95c1-5c06ee39c2bb.fbx` | A person runs forward, jumps, plants one foot high on a wall in front, kicks off hard, turns half around in midair and leaps away in the opposite direction, rising with both arms reaching up. |
| `roll-forward.fbx` | `files.artificialstudio.ai/510cc903-c7be-4697-a04d-20d8b50099fa.fbx` | A person jogs forward, dives low into one fast forward shoulder roll on the ground, comes up onto both feet and keeps jogging straight ahead. |
| `roll-back.fbx` | `.../01e7bc26-2f12-4c34-b08b-317494748183.fbx` | A person stands still, then drops backward into one fast backward roll on the ground over one shoulder, and quickly stands up again, facing the same direction as at the start. |
| `roll-left.fbx` | `.../0115e695-9915-4aa8-9308-6018f0735f20.fbx` | A person stands still, then dives to the left side into one fast combat shoulder roll on the ground, travels to the left, and quickly stands up again, facing forward as at the start. |

**Eight clips from three** (`anim/roll_clip.py`): right is left mirrored; each diagonal is the front or back roll turned
45 degrees. The motions push hands and feet under the floor, which made the height jump by up to 41 cm a key: short
spikes are filtered out of the height and the limbs are bent up by IK. Offline, the lowest point is -10 cm (one knee,
side rolls, last keys) and the pelvis moves at most 10 cm a key.

**In game** (the user, 2026-12-22: "great job"): straight rolls went 528 to 669 cm by the log; a fall off a ledge ended
the roll; a refused dodge was no roll. Once the crouch keys read as none while a building was being placed. To watch: a double tap while sprinting (crouch starts a slide), a drawn weapon
(the dodge then strafes), feet sliding from 0.85 to 1.2 s (the character has its full speed again while the clip is
still getting up).

## The wall kick (2026-12-22)

Asked for: jump towards a wall without the suspensor belt, press jump again, and kick off it, away and higher, with the
highest point one tile from the wall, so parallel walls can be climbed. **The key became crouch**: the user found that
jump pressed again beside a wall makes the character grab and climb it, and crouch does nothing in the air. The belt is
switched on by holding jump.

**The game** (`probe28`): `JumpZVelocity` 642, `GravityScale` 1.75, `AirControl` 0.303 (times 2.33 below 280 cm/s),
`FallingLateralFriction` and `BrakingDecelerationFalling` 0, `bOrientRotationToMovement` true. The movement component
has `IsUsingSuspensorBelt()` and `IsSuspending()`. A box trace's `hit.ImpactNormal` comes back as `{X, Y, Z}`.

**Driven in game** (`probe29`, the mod's own scripts, walls 432 cm apart): 60 cm off the wall gives 837 cm/s away and
926 cm/s up. The push held towards the wall changed nothing. The first kick reached the other wall 2.1 m higher, the
second ended 5.3 m above the floor, and air control and rotation were as before afterwards. A mid-air crouch press never
crouched the character. **Under a ceiling the rise stops**: a first test spot had a roof, and the speed up went from 887
to 0 about 30 cm above the kick.

**"The animation is barely noticeable"** (user, 0.1.14: 0.7 s of `wall-kick.fbx` from 1.25 s, launched on the press).
Not blending: the bones read in game during their kick (`probe30`) matched the clip to a few cm, at full weight until
0.5 s. The design: nothing happened on the wall (turned and gone at 9 m/s on the press), the stretched push-off came
0.2 s later, 2 m out, and the camera sits behind, so the flight comes straight at it.

**0.1.15** holds the capsule on the wall for `PLANT` 0.3 s, drawn to `PLANT_AT` 50 cm, and the clip
(`anim/wallkick_clip.py`, 0.9 s) plays the source's 1.08 to 1.45 s in that time (plant, turn, stretch: 1.23 times its
pace), then its own pace. A plant that still launched at 1.24 s of the source was drawn first and dropped: the turn and
the stretch would again have been in the air. 15 degrees more turn at the push point the leg back at the wall (without
it, along the wall). Drawn against the wall the feet are on it through the plant; the user has since played it and
asked for nothing more. Gravity is
kept from building up by setting the velocity every frame, so `GravityScale` is never written.

The wall was read about 13 cm short: a box trace 18 cm to each side touches a slanted wall (the 45 degree rays) with its
corner first. The kick feels with `THIN` 2 cm. The belt refusal is confirmed in the user's log.

**Angles between frames** (`fbx.py`): a rotation going from 179 to -179 degrees between two source frames was blended the
long way, which turned a joint round for one key. It did so in the kick and in five of the rolls (an elbow, or the hips);
fixed by unwrapping the curves. The vault and climb clips did not change.

**Never off a climb** (0.1.16; the user: a kick there kills whoever only meant to drop). The kick asked for the falling
mode, but the crouch press that lets go of a wall has already made the character fall when the mod sees it. A fall that
began in movement mode 6 (the climb, 6/2) now has no kick until the ground. Confirmed in the
user's log (`no wall kick: let go of a wall`). The game's dodge is mode 6 too, so
a dodge off a ledge has no kick either.

## The landing roll (0.1.17)

Asked for: falling from a wall's height or more, roll forward on touching the ground. **No dodge**: the game's goes
backwards with no key held and is refused without stamina, so `rolling.lua` plays the forward clip and pushes as the roll
does after its dodge. **The trigger is the height come down** from the highest point (`LAND_FROM` 378; a wall is 385, a
kick off flat ground peaks at 370, a jump off a half wall 309), with the speed last seen only as a gate (`LAND_SPEED`
1000) against a slow descent with the suspensor belt. The height stood at just before counts too, as a capsule walking
off an edge sinks before it falls. The clip starts `LAND_SKIP` 0.25 s in: before that it jogs and dives.
`bCanWalkOffLedges` is off meanwhile: nobody asked for this roll, so it must not carry them off a roof. Confirmed in
game by the user: 11 `landing roll:` lines in the log, and 2 refused as meant (351 cm down, and a 555 cm belt descent
at 500 cm/s). Released as 1.0.0 (Nexus mod 141, file 1053).

## Hands off while rolling, and no vault up a slope (2026-12-25)

**The user:** while rolling "the player can still shoot and reload and perform actions"; and running up a slope, the vault
sometimes plays, "when going from a normal incline into a foundation".

**The roll.** The game's own dodge forbids things with gameplay tags: `GA_Dash` carries `Rules.Block.Reload` and
`Rules.Block.GameplayAction` (its `ActivationOwnedTags`), but only while it runs, 0.3 s of our 1.2, and never
`Rules.Block.Attack`. `rolling.lua` now sets the tags in `roll.BLOCKED` from the dodge's start to the clip's end, through
`DuneCheatManager:AddCharacterLooseGameplayTag(string)` and `RemoveCharacterLooseGameplayTag`. Read in the exe: the
character's "may attack" check (0x3527e70, called by the weapon component) refuses with `Rules.Block.Attack`; the call adds
a loose tag, counted and not saved. A trigger already held is let go with `ClientStopFire` and `ServerEndWeaponAttack`.
Not chosen: the input contexts (`DisableWeapons` blocks the weapon keys and the shortcuts, `GUIPlayerStatus` all but
movement; tables `DT_IMC_*`), as a key layer would not stop a reload the game resumes by itself, and the crouch keys would
read as none; an infinite effect (`GE_BlockItemSwitch`), as effects may be saved.

**The slope.** The user's log had about ten of these: `49 cm high, under 20 cm deep, floor behind at 44 cm; started 128 cm
before it at 786 cm/s`. The slope's crest stands a few cm above the foundation, so it measured as a thin rail, and only
getting up *onto* something asked for a 46 cm rise at the face. `vault.decide` now asks for it before either.

Offline tests pass, and the four slopes made from the log vault with the old code. **Tried in game the same day** (the user:
"everything seems to be working now"): 12 rolls and 2 landing rolls, each ended after 1.2 s; 5 vaults, all over things 93 to
110 cm high; `no step up` 4 times; no errors in either log. The logs do not show the tags themselves.
Packaged as 1.0.1.

## Through a pentashield on a railing (2026-12-25)

**The user:** "if there is a pentashield on the railing, it stops the vault animation". The log had `no room above` for nearly
every run at it. The shield's box blocks pawns, so the traces took it for a wall; the game lets those on the shield's
`m_PlayersWithAccess` through by its own means (not by the capsule's ignore list: that was empty, 5 m from the shield).
`probe31` in the user's game: 28 shields, 24 with one player on the list, 4 with none (3 of these switched off). Above the
railing the sweep met only the shield, and with it in the trace's ActorsToIgnore the way was free. `world.lua` now leaves a
shield it meets out when its list is not empty; one with an empty list stays a wall. The wall kick uses the same traces, so
there is no kick off a shield the player can walk through. The offline tests pass, and fail with the old traces. **Tried in game
the same day** (the user: "it seems to be working fine"): 10 vaults over a 108 cm railing, none refused with `no room above`, no
errors; the log does not say which railings had a shield. One vault ended 0.05 s early with `movement mode 1 had taken over`, as
the game lifted its `LoadingInvulnerability` just after loading. Not tried, as far as known: a shield that lets nobody through,
and a half wall with a shield. Packaged as 1.0.2.

## Probes

`probe01`–`03`, `11` classes, members and values; `04`, `10` animation listing; `05`–`07`, `13` animation facts; `08`
player state; `09`, `12` play clips on the player; `14`, `15`, `19`, `21`, `22`, `23` find and measure obstacles; `16`, `17` input; `20`, `24`, `25` the
mod's own sweeps and decision; `26`, `27` the game's dodge and how to make it longer; `28`, `29`, `30` the wall kick;
`31` pentashields.
`trial.sh` (with `probe18_trial.lua` and `summarize_trial.py`) drives one run at an obstacle; the logs are in `trials/` (not committed).
