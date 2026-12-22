# Improved Movement (0.1.4, early prototype)

Single-player movement mod for Dune: Awakening. Its first piece is vaulting: run into a low railing and your character
goes over it instead of stopping.

## How to try it

1. Build a railing on a floor, with floor on both sides of it.
2. Stand a few steps away from it and face it.
3. Run straight at it. Just before you reach it, your character puts the left hand on it, swings both legs over it to
   the right and runs on. At a sprint the vault starts a little earlier and slows down over the top.

## When it vaults

- You are on foot, not crouched, running in the direction you are facing.
- The obstacle is between knee height and chest height (46 to 130 cm).
- It is thin: about 85 cm deep at most, measured the way you are running.
- There is enough headroom above it and nothing standing close behind it.
- There is floor behind it that is at most 1.5 m lower. At a sprint it does not need that floor: you go over the top
  and fall, and a long fall hurts as usual.

It does nothing at walls, at half walls taller than your chest, at large chests or at stairs. At a run it also does
nothing at a ledge with a long drop behind it.

## How it works

For the half second of a vault the mod moves your character along the arc itself and plays its own side vault
animation; then you have control again. It saves nothing.

The animation is a file in the `Paks` folder. The game only loads a file like that with a signature bypass installed. If
the file does not load, the mod plays one of the game's climbing animations instead. To turn it off, disable the mod in the launcher. Its messages
are in `UE4SS.log`, in lines that start with `[ImprovedMovement]`.
