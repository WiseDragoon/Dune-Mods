# Improved Movement (0.1.1, early prototype)

Single-player movement mod for Dune: Awakening. Its first piece is vaulting: run into a low railing and your character
goes over it instead of stopping.

## How to try it

1. Build a railing on a floor, with floor on both sides of it.
2. Stand a few steps away from it and face it.
3. Run straight at it. Just before you reach it, your character goes over it in a short, low arc and runs on.

## When it vaults

- You are on foot, not crouched, running in the direction you are facing.
- The obstacle is between knee height and chest height (46 to 130 cm).
- It is thin: about 85 cm deep at most, measured the way you are running.
- There is enough headroom above it and nothing standing close behind it.
- There is floor behind it that is at most 1.5 m lower.

It does nothing at walls, at half walls taller than your chest, at large chests, at stairs, or at a ledge with a long
drop behind it.

## How it works

For the half second of a vault the mod moves your character along the arc itself and plays one of the game's climbing
animations; then you have control again. It saves nothing. To turn it off, disable the mod in the launcher. Its messages
are in `UE4SS.log`, in lines that start with `[ImprovedMovement]`.
