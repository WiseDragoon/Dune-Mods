# Damage Numbers (1.0.3)

**New in 1.0.3:** two fixes.

- Flamethrowers hurt the Training Dummy now, and their numbers show. Before, the dummy's model stopped the flames before
  they reached it, so nothing happened.
- The game no longer slows to a crawl when many numbers are on screen. Before, the game drew every number three times.
  With nine enemies burning at once, the frame rate fell from about 100 to between 3 and 12 frames per second.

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

All of this was measured in game first (2026-11-29 and 2026-12-23, through the DevBridge, and read in the game's code):

- **The numbers.** Every HUD has a damage-number layer, hidden by default, that can draw a number at a place in the
  world. Twice a second the mod looks for a new HUD (the game builds one at every map load) and shows its layer.
- **The hits.** The game tells your player controller of every hit you deal and take: the amount, where it landed, crit,
  shield and the damage type. The mod listens to those two calls and has the layer draw one number for each hit, in the
  damage type's own color, and a second one in blue for the part a shield took.
- **Why not the game's own switches.** The layer can also listen to the hits itself, with two switches that only
  developer commands flip. The mod used them before. Switched on, the game draws every number three times, exactly on top
  of each other, and goes through all the numbers on screen for each new one. With nine people burning at once, about 130
  hits a second, that took the game down to 3 frames a second. With one number per hit, it stays around 40.
- **The size.** Each number scales itself every frame by its distance, between a smallest scale (1.5 times its text, at
  30 m and beyond) and a largest (4 times, up close). New numbers start from the game's class defaults for those two
  values, and the size setting scales them.
- **Whole numbers.** The game writes up to three decimals (2,509.04), and none for a whole amount. The mod rounds the
  amount before the number is made (2,509). Amounts under 1, such as heat or thirst ticks, keep theirs: rounded they
  would read 0 or 1.

- **The dummies.** A soldier hit by a player takes damage only when it carries the game's hostile tag, which a soldier
  with no AI never gets; the mod gives it the game's own hostile effect. It also joins the field soldiers' team, which
  lock-on abilities and area weapons look for. Its health and armor are its own attributes, written by the mod. Its
  model is the piece's, attached to it, and lets weapons through to it, flamethrowers included.

Cost: about 0.1 ms for each hit; a listing of the damage-number layers twice a second (0.35 ms); a listing of the placed dummies once a second;
a look at each dummy's soldier ten times a second.

## Removing it

Remove it in the launcher. Placed Training Dummies come back as CHOAM side tables (see above); nothing else in your
save depends on it. The next time the game starts, its numbers are off again.
