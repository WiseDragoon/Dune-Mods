# Improved Movement (0.1.0, early prototype)

Single-player movement mod for Dune: Awakening. Its first piece is vaulting: run at a low railing and your character
goes over it instead of stopping.

## How to try it

1. Build a railing on a floor, with floor on both sides of it.
2. Stand a few steps away from it and face it.
3. Run straight at it. Your character jumps over it while playing one of the game's climbing animations.

## When it vaults

- You are on foot, not crouched, running in the direction you are facing.
- The obstacle is between knee height and chest height (46 to 115 cm).
- It is thin: about 85 cm deep at most, measured the way you are running.
- There is room to pass over it, and there is floor behind it that is at most 1.5 m lower.

It does nothing at walls, at half walls taller than your chest, at large chests, at stairs, or at a ledge with a long
drop behind it.

## How it works

The mod presses the game's own jump a little before the obstacle and plays the animation while you are in the air. It
does not move your character itself and it saves nothing. To turn it off, disable the mod in the launcher. Its messages
are in `UE4SS.log`, in lines that start with `[ImprovedMovement]`.
