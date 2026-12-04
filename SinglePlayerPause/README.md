# Single Player Pause (UE4SS Lua mod)

Pauses Dune: Awakening's single-player world:
- while the **Escape menu** is open;
- on the **Pause** key, as a toggle.

It does nothing while another player is connected: it checks for exactly one entry in the game state's `PlayerArray`.

Status (2026-11-24, v1.4.x): works. No freeze or jank on resume, confirmed by the user.

## How it works (`Scripts/main.lua`)

- **Pause:** `GameplayStatics:SetGamePaused(pc, true/false)`. Single-player is an in-process listen server
  (`Survival_1?listen`), so the local game has authority over the world.
- **Pulses while paused:** every 500 ms (`PULSE_MS`) the world is unpaused, and `ExecuteInGameThreadAfterFrames(1, ...)`
  pauses it again on the next engine tick. So exactly one world tick runs per pulse. The world moves at about 2–3% speed
  while paused (about 15 s of game time over 10 minutes). Each pulse takes about 17 ms of real time.
- **Escape menu:** `NotifyOnNewObject('/Script/DuneSandbox.InGameMenuWidget')` catches the Blueprint
  `W_EscapeMenu_C`, because UE4SS matches subclasses. The widget stays alive, collapsed, while closed, so "open" means
  `IsVisible()`, with `IsActivated()` as a fallback. It is polled every 250 ms on the game thread.
- **Pause key:** `RegisterKeyBind(Key.PAUSE)`, then `ExecuteInGameThread`. A menu pause and a manual pause are tracked
  separately, so closing the menu doesn't undo a Pause-key pause.

## Why it works this way (findings)

**Time dilation doesn't work.** Dune's world ignores `WorldSettings.TimeDilation`.
- `GameplayStatics.SetGlobalTimeDilation` reads back 1.0.
- Writing the property directly sticks at 0.0001, but game time (`GetTimeSeconds`) still advanced 1:1 with real time.

**A plain `SetGamePaused` freezes the game on resume.**
- While paused, frames run normally (about 80 fps) and game time stops.
- The first unpaused tick then stalls, and the stall grows faster than the pause:

  | Paused for | Freeze on resume |
  |---|---|
  | 13.6 s | 15.7 s |
  | 19.4 s | 31.6 s |
  | 43 s | about 5 min |

- winedbg samples taken during the stall:
  - The **GameThread** waits inside the engine tick, at `UFGLWorldSubsystem_OnTickgroupEnd` / `WaitForTick`.
  - **Foreground Worker #1** runs Funcom's FastGameLogic ("FGL") scheduler: `FProcessorGraphTask::DoTask` →
    `TryDispatchProcessors`, at RVAs 0x1b92520 and 0x1bacc80 in build 26592269.
  - FGL is Funcom's ECS-style system that runs the world's game logic each tick (`Engine/Plugins/Funcom/FastGameLogic`).
- So FGL builds up a backlog while the world is paused, and the first unpaused tick processes all of it at once. The
  "Very long time between ticks" (NetDriver) and "Exceeded MaxNumSteps" (vehicle lock-step) lines in the game log are
  consequences of that long frame, not causes.
- Letting one tick through every 500 ms keeps the backlog at a normal frame's worth.

## Tools used

- UE4SS 3.0.1-1140-gf58e8f84 Lua API: `ExecuteInGameThreadAfterFrames` exists in this build and needs the EngineTick
  hook, which works in Dune.
- Freeze diagnosis: attach winedbg from the Proton build to the running game (see the Dune-Launcher memory notes for the
  command). Get thread names with `info thread`, then `bt 0x<tid>`. Map exe offsets to functions with the `.pdata`
  table and the strings each function references.

## Packaging

`mod.json`: schemaVersion 2, `type: lua`, id `SinglePlayerPause`. It pins UE4SS `3.0.1-1140-gf58e8f84`. To package:
`cd ~/Git/dune-mods && zip -qr ~/Downloads/Mods/Dune/SinglePlayerPause.zip SinglePlayerPause`
