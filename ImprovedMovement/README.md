# Improved Movement (0.1.6, early prototype)

Single-player movement mod for Dune: Awakening. Its first piece is vaulting: run into a low railing and your character
goes over it instead of stopping.

## How to try it

1. Build a railing on a floor, with floor on both sides of it.
2. Stand a few steps away from it and face it.
3. Run straight at it. Just before you reach it, your character puts the left hand on it, swings both legs over it to
   the right and runs on. At a sprint the vault starts a little earlier and slows down over the top.
4. Run at a crate or a container: you jump up, put the left hand on it, tuck your legs under you and run on.

## When it vaults

- You are on foot, not crouched, running in the direction you are facing.
- The obstacle is between knee height and chest height (46 to 130 cm).
- There is enough headroom above it.

What happens then depends on how deep the obstacle is, measured the way you are running:

- Up to about 85 cm deep, you go over it. Nothing may stand close behind it, and there must be floor behind it that is
  at most 1.5 m lower. At a sprint it does not need that floor: you go over the top and fall, and a long fall hurts as
  usual.
- Deeper than that, for example a crate or a container, you vault up onto it and keep running on top. It has to rise
  straight from the ground, so stairs and slopes are run up as before. At a run there must also be ground beyond it; at
  a sprint it does not matter.

It does nothing at walls or at half walls taller than your chest.

## How it works

For the half second of a vault the mod moves your character along the arc itself and plays its own animation, one for
going over and one for getting up onto something; then you have control again. It saves nothing.

The animations are files in the `Paks` folder. The game only loads files like that with a signature bypass installed. If
they do not load, the mod plays one of the game's climbing animations instead. To turn it off, disable the mod in the launcher. Its messages
are in `UE4SS.log`, in lines that start with `[ImprovedMovement]`.
