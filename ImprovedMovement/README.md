# Improved Movement (0.1.13, early prototype)

Single-player movement mod for Dune: Awakening. Its first pieces are vaulting, climbing and rolling: run into a low
railing and your character goes over it instead of stopping, run at a half wall and it climbs on top, tap crouch twice
and it rolls.

## How to try it

1. Build a railing on a floor, with floor on both sides of it.
2. Stand a few steps away from it and face it.
3. Run straight at it. Just before you reach it, your character puts the left hand on it, swings both legs over it to
   the right and runs on. At a sprint the vault starts a little earlier and slows down over the top.
4. Run at a crate or a container: you jump, touch its top with the left hand, pass just over its edge, land on one foot
   and run on.
5. Run at a half wall: you leap, catch its top with both hands, pull yourself over, crouch and stand up on it. A sprint
   gives a different climb, with a longer leap.

## When it vaults or climbs

- You are on foot, not crouched, running in the direction you are facing.
- The obstacle is at least knee height (46 cm) and at most 2.15 m.
- There is enough headroom above it.

Above chest height (130 cm) you climb it and stand on top; its top has to be flat, though it may rise a step behind the
edge, as with a roof laid on a half wall. You stop there, and if you keep
holding forward on a thin wall you walk off its far side.

Up to chest height, what happens depends on how deep the obstacle is, measured the way you are running:

- Up to about 85 cm deep, you go over it. Nothing may stand close behind it, and there must be floor behind it that is
  at most 1.5 m lower. At a sprint it does not need that floor: you go over the top and fall, and a long fall hurts as
  usual.
- Deeper than that, for example a crate or a container, you get up onto it and run on. It has to rise
  straight from the ground, so stairs and slopes are run up as before. At a run there must also be ground beyond it; at
  a sprint it does not matter.

It does nothing at full walls.

## How to roll

1. Stand on open ground.
2. Press your crouch key twice quickly. It is whatever you have bound to crouch, for example the left Ctrl key, or a
   click of the right stick on a gamepad. Your character rolls backwards, as a dodge does when you hold no movement key.
3. Now hold a movement key and tap crouch twice again. Your character rolls the way it would dodge: forwards, to a side,
   backwards or diagonally, as seen from where it faces.

A roll starts with the game's own dodge. It costs the same stamina, has the same wait before the next one and protects
against melee hits as a dodge does. It carries you almost twice as far and takes a little over a second.
There is no roll while a menu is open, while you are not walking on the ground, or when the game refuses to dodge, for
example when you do not have enough stamina.

## How it works

Going over takes about half a second: the mod moves your character along the arc and plays its side vault animation.
Getting up onto something takes about 1.2 seconds: the mod carries you up, and on top you can steer and stop, but you
are no faster than its animation shows until it ends. Climbing takes about 1.2 seconds at a run and 1.4 at a sprint,
and you have control again once you stand on top. The mod saves nothing.

The animations are files in the `Paks` folder. The game only loads files like that with a signature bypass installed. If
they do not load, the mod plays one of the game's climbing animations instead, and tapping crouch twice only makes your
character dodge. To turn it off, disable the mod in the launcher. Its messages
are in `UE4SS.log`, in lines that start with `[ImprovedMovement]`.
