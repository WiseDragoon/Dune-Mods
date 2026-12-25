# Improved Movement (1.0.2)

**Required: [SigBypass](https://www.nexusmods.com/duneawakening/mods/140), the signature bypass that lets the game load mod paks. Install it
first: without it the animations do not load.**

**New in 1.0.2:** a pentashield on a railing no longer stops the vault. In 1.0.1 the mod took every pentashield for a solid wall, so there was no
vault over a railing with a shield on it, and no climb onto a half wall with a shield above it. The mod now ignores a shield that lets you through.
A shield that does not let you through still stops you. The same goes for the wall kick: you cannot kick off a shield that you can walk through.

**New in 1.0.1:** two fixes. First, you can no longer shoot, reload or do anything else with your hands while you roll. A roll lasts 1.2 seconds,
and in 1.0.0 you could keep firing and reloading all through it. Everything works again as soon as the roll is over. Second, running up a slope no
longer starts a vault. In 1.0.0 the top of a slope that ends at a foundation could count as a railing, because it stands a few centimetres above
the foundation. An obstacle now has to rise at least 46 cm straight up from the ground in front of it.

Single-player movement mod for Dune: Awakening with vaulting, climbing, rolling and wall kicking: run into a low railing and your character goes over it instead of stopping, run at a half wall and it climbs on top, tap
crouch twice and it rolls, press crouch in the air beside a wall and it kicks off it, come down from high up and it rolls
as it lands.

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
- The obstacle is at least knee height (46 cm) and at most 2.5 m.
- It rises that much straight up from the ground in front of it. Stairs and slopes do not, so you run up them as before,
  also where a slope ends at a foundation.
- There is enough headroom above it. A pentashield that lets you through does not count, so you vault through a shield that
  stands on a railing. A shield that does not let you through still stops you.

Above chest height (130 cm) you climb it and stand on top, up to 2.5 m, which is a half wall with a thick roof laid on
it. Its top has to be flat, though it may rise up to 65 cm behind the edge, as with such a roof. You stop there, and if you keep
holding forward on a thin wall you walk off its far side.

Up to chest height, what happens depends on how deep the obstacle is, measured the way you are running:

- Up to about 85 cm deep, you go over it. Nothing may stand close behind it, and there must be floor behind it that is
  at most 1.5 m lower. At a sprint it does not need that floor: you go over the top and fall, and a long fall hurts as
  usual.
- Deeper than that, for example a crate or a container, you get up onto it and run on. At a run there must also be ground
  beyond it; at a sprint it does not matter.

It does nothing at full walls.

## How to roll

1. Stand on open ground.
2. Press your crouch key twice quickly. It is whatever you have bound to crouch, for example the left Ctrl key, or a
   click of the right stick on a gamepad. Your character rolls backwards, as a dodge does when you hold no movement key.
3. Now hold a movement key and tap crouch twice again. Your character rolls the way it would dodge: forwards, to a side,
   backwards or diagonally, as seen from where it faces.

A roll starts with the game's own dodge. It costs the same stamina, has the same wait before the next one and protects
against melee hits as a dodge does. It carries you about half as far again and takes a little over a second.
While your character rolls you cannot attack, aim, reload, switch or holster your weapon, heal, use abilities or interact
with anything. If you were already firing, the firing stops. You can do all of it again as soon as the roll is over. The
landing roll below works the same way.
There is no roll while a menu is open, while you are not walking on the ground, or when the game refuses to dodge, for
example when you do not have enough stamina.

## The landing roll

When you come down from a wall's height (about 3.8 m) or higher, your character rolls forward as it touches the ground,
without your pressing anything. A jump or a single wall kick from flat ground is not high enough. It costs no stamina.
It rolls the way you were moving, or the way you were facing after a straight drop, and it stops at a ledge instead of
rolling off it. A slow way down with the suspensor belt gives no roll. The roll does not change the damage the game gives
for a fall.

## How to wall kick

1. Stand a few steps from a full wall and face it.
2. Jump towards it with a short tap of the jump key. Holding the key turns on the suspensor belt, and there is no kick
   with the belt on.
3. While you are in the air and close to the wall, press your crouch key once. Your character plants a foot on the wall
   for a moment, then turns round, pushes off and flies up and away from it.
4. To climb, find two walls that face each other about one floor tile apart. Kick off one, and when your character
   reaches the other, press crouch again. Each kick takes you a little over 2 m higher.

The highest point of a kick is one floor tile (5.12 m) from the wall and about 2.5 m above where it started. Your
character flies straight until then, and after it you can steer again. You fall as after a jump, so a long fall hurts.
A ceiling stops the rise. The kick costs no stamina. There is no kick while the suspensor belt is on, while a menu is
open, or off the wall you are already flying away from.

On a wall you are climbing, crouch only lets go, as it always did. From then until your feet are on the ground there is
no kick, so you can drop down a wall without being thrown off it.

## About the animations

I am not an animator, so the animations may look sloppy here and there. If you want to contribute better ones, contact me
on the mod's Nexus page.

## How it works

Going over takes about half a second: the mod moves your character along the arc and plays its side vault animation.
Getting up onto something takes about 1.2 seconds: the mod carries you up, and on top you can steer and stop, but you
are no faster than its animation shows until it ends. Climbing takes about 1.2 seconds at a run and 1.4 at a sprint,
and you have control again once you stand on top. The mod saves nothing.

The animations are files in the `Paks` folder. The game only loads files like that with a signature bypass installed
([SigBypass](https://www.nexusmods.com/duneawakening/mods/140)). If they do not load, the mod plays one of the game's climbing
animations instead, tapping crouch twice only makes your character dodge, there is no landing roll, and a wall kick has
no animation. To turn it off, disable the mod in the launcher. Its messages
are in `UE4SS.log`, in lines that start with `[ImprovedMovement]`.
