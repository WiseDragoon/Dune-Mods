# Damage Numbers (1.0.2)

Single-player floating combat text for Dune: Awakening. When you hit something, a number pops up where the hit landed,
showing the damage it did, as a whole number. Numbers are colored by damage type, and crits and shield hits are
shown their own way.
Numbers for the damage you take are a setting. And a **Training Dummy** to hit, in the build menu.

The numbers are the game's own. It ships them in its HUD but switched off, with no setting for them; this mod switches
them on, puts them in the right place on any screen shape, and lets you choose their size.

The numbers need nothing else and never touch the save. The Training Dummy is a WiseCore piece, so the mod needs
WiseCore (1.0.0 or newer; it no longer needs NBS Core).

## Settings

In the **NBS Settings** menu (F10, with NBS Settings installed), in **Mod Settings** (the game's Settings page, with
NckDotCom's Mod Settings installed; since this version), the launcher's gear, or `mod.ini`. Changes made in either
menu apply at once.

| Setting | Default | Meaning |
|---|---|---|
| Numbers for damage you deal | on | Numbers where your hits land. |
| Numbers for damage you take | off | Numbers for the hits you take, in the game's style for them. |
| Number size (%) | 50 | Size in percent of the game's own (25 to 200). The game's own size is up to 4 times the HUD's text up close, shrinking with distance. Numbers already on screen keep the size they started with. |
| Training dummy armor (%) | 0 | How much damage the dummies take off with armor (0 to 100), for all eight damage types the game armors against. 0 shows your raw damage; the soldiers the dummy is built on have 44. |

## Training Dummy

In the build menu's **WiseCore** tab, section **Special** (10 Granite Stone, 5 Iron Ingots; unlocked with the basic storage
container). Place, move and dismantle it like any piece. Hit it with anything:

- It never dies: 1 trillion health, refilled ten times a second (your sword's millions included). A finishing move on a
  kneeling target kills without touching health (no number, either), and the game's own kill can't be blocked; the dummy
  is replaced by a fresh one a tenth of a second later.
- It never moves or turns. A gravity grenade shakes it while it lasts, then it is back.
- Headshots count on its head, and lock-on abilities (Weirding Step) lock on it. Area weapons hit it too.
- Bleeding, fire and poison tick on it, with their numbers.
- No blood to harvest from it, and no experience for killing it.
- Its armor is the setting above.

How: only characters give damage numbers, so inside each placed dummy the mod puts one of the game's soldiers, hidden,
with no AI, frozen in its rest pose and scaled to the dummy's size. That soldier takes the hits. Its arms stick out of
the model (in its rest pose they are spread), so shots just beside the dummy's shoulders count too.

**Removing this mod or WiseCore** is safe for the world: a placed dummy then loads as a CHOAM side table, its base
(the game's own recovery), and stays one once saved. **Updating from 0.2.x:** dummies placed with 0.2.x are NBS pieces;
dismantle them before updating (with NBS Core still installed), then build them again from the WiseCore tab.

## Ultrawide screens

The game keeps its HUD in a 16:9 area in the middle of wider screens, but places these numbers as if that area were the
whole screen. On a 32:9 screen they appeared a quarter of the screen to the right of their target. The mod moves the
number layer, and only that layer, so it covers the whole screen; the rest of the HUD stays where it was. On a 16:9
screen this changes nothing.

## How it works

All of this was measured in game first (2026-11-29, through the DevBridge, and read in the game's code):

- **The numbers.** Every HUD has a damage-number layer. The game hands it every hit you deal and take (the amount,
  where it landed, crit, shield, the damage type's color), and the layer draws a number there, but only while its two
  switches are on: one for damage dealt, one for damage taken.
- **The switches.** Only two developer commands flip them, through the HUD. The game builds a new HUD with both off at
  every map load. So twice a second the mod looks for a new HUD; on one, it runs the game's own commands to flip the
  switches to your settings. The commands run on a cheat manager object the mod makes for them, inside your player
  controller. The command for dealt damage also flips a hidden debug setting; nothing was seen to change with it.
- **The size.** Each number scales itself every frame by its distance, between a smallest scale (1.5 times its text, at
  30 m and beyond) and a largest (4 times, up close). New numbers start from the game's class defaults for those two
  values, and the size setting scales them.
- **Whole numbers.** The game writes up to three decimals (2,509.04). The mod rounds each new number's text before it
  is first drawn (2,509), keeping the crit mark (9,102!). Amounts under 1, such as heat or thirst ticks, keep theirs:
  rounded they would read 0 or 1.
- **A quirk of the game's left alone.** The layer listens to your hits twice, and once more after it is moved, so the
  game draws each number three times, exactly on top of each other. On screen that's one number.

- **The dummies.** A soldier hit by a player takes damage only when it carries the game's hostile tag, which a soldier
  with no AI never gets; the mod gives it the game's own hostile effect. It also joins the field soldiers' team, which
  lock-on abilities and area weapons look for. Its health and armor are its own attributes, written by the mod. Its
  model is the piece's, attached to it, and lets weapons through to it.

Cost: a listing of the damage-number layers twice a second (0.35 ms); a listing of the placed dummies once a second;
a look at each dummy's soldier ten times a second.

## Removing it

Remove it in the launcher. Placed Training Dummies come back as CHOAM side tables (see above); nothing else in your
save depends on it. The next time the game starts, its numbers are off again.
