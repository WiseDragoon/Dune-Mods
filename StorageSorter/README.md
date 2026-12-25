# Storage Sorter (1.10.0)

**New in 1.10.0** (it needs WiseCore 1.1.9 or newer):

1. **You choose the sorter's look by its picture.** Press E, and a window shows a picture of every look: the container and the 129 characters, in
   groups such as Arena, Atreides, Harkonnen and Smugglers. Scroll with the mouse wheel and click one, and the sorter shows it. Before, E and F
   went through them one at a time. For example, a character in the middle of the list was 65 presses away from the container; now it is one
   press and one click. F alone does nothing on the sorter now, and holding F still opens Manage.
2. **The storage report opens in a window.** Hold E on the sorter, and a window shows the whole report at once: a line for each storage name, with
   the volume used and held at the right. When the report is longer than the window, scroll it with the mouse wheel. It stays open until you
   close it. Before, the report came as messages at the side of the screen, 10 lines at a time, and they went away by themselves. For example, a
   base with 25 storage names needed 3 holds of E; now it takes one.

**New in 1.9.5: the Vehicle Service Crane loads the guns of the Regis Tank.** After each trip, the tank's flamethrower is filled up
with Incendiary Gel, and its dart gun, the normal or the unique one, with Heavy Darts, from the base's storages. Two new settings say
how much: "Incendiary Gel per tank" and "Heavy Darts per tank", both 1000 by default. For example, a dart gun that comes back with 340 Heavy
Darts gets 660 more. Set one to 0 and that gun is left alone. Before, the crane tried to load rockets into the tank and tried again
every minute. The game refused them each time and nothing was lost, but the tank never got its own ammunition. The rockets of buggies
and ornithopters work as before.

**New in 1.9.4:** one fix. Sometimes the sorter did nothing and the Storage Terminal showed no items until you closed the game and
opened it again. When the game opens, the sorter checks that it can read the game's items. It made that check only once, and on some
starts it came before the game was ready. The check then failed, and everything the mod does stayed off, although the next start of
the same game could be fine. Now the sorter makes the check when a map has loaded, which starts with the main menu. If the check
fails there, the sorter makes it again when your save loads and each time you travel, until it passes. Nothing else changed.

**New in 1.9.3: storage names work in every language of the game.** Before, the sorter only understood letters of the English
alphabet, so in a Russian game a chest named "слиток" (ingot) took nothing. Now you can name your storages in any of the game's
14 languages, and that chest takes every ingot. The Terminal's search box also ignores capital letters in every language now.
The special chests Dump, Blacklist, Trash and Trashlist have a name in each language too ("Where an item goes", below,
has the table).
Three things about names changed as well. First, a chest named after a metal takes every item with that metal in its name.
Before, "Iron" took only Scrap Iron, because "Scrap" counted as a quality of iron. Now it takes Iron Ore, Iron Ingots,
Spice-infused Iron Dust and Scrap Iron. The same goes for Steel, Aluminum, Duraluminum and Plastanium. Second, little words
like "of", "the" and "my" no longer count by themselves, so a chest named "Stuff of John" is yours and the sorter leaves it
alone. Third, the names of your character's skills no longer count as item names, so a chest named "Mine" is yours too, although
"Gravity Mine" is a skill.

**New in 1.9.2:** three fixes, and nothing else changed.
First, the stutter once a second that appeared after travelling from a base to a map without one, such as Arrakeen or Smuggler's
Run, is gone. Every second the sorter looked up the game's Manage window class, to put the sorters' prompt lines right. That class is
only loaded in a map with a base, so there the lookup failed twice a second, 28 milliseconds each time, and the game stuttered
once a second until you travelled back. Now the sorter looks it up only where one of its sorters stands.
Second, the sorter does less repeated work. A round is not planned again when nothing it reads has changed since a round that found
nothing to move, and the planner remembers what it would otherwise work out again for every stack (a storage's name, what a
specialized storage takes, the room a chest has). What a round moves is the same as before.
Third, the sorter leaves the personal crafting window alone. That is the crafting window in the player menu, for crafting without a
fabricator. The sorter took it for the window of a station in a base and wrote the counts of all your bases into it, so it listed
items as craftable that were not in your backpack and Craft then failed, and on one player's computer the game crashed when they
moved between the tabs of the player menu. Now the sorter touches only the crafting window of a station that stands in a base, and
writes "crafting window left alone" to UE4SS.log once for any other window.

**New in 1.9.1:** a storage whose name is your own label ("My Stuff", "Misc") is left alone again, as it always should have been.
Two things broke it. First, the sorter counted every word of every row of the game's item tables as part of an item name, and those
tables also hold quest notes and rows the game no longer uses: "Important Note for My Relief" made "my" a word of an item name, and an
unused row called "Misc Clothing Component" did the same for "Misc", so a chest named "My Stuff" or "Misc" counted as a named chest
and was emptied. Now quest items and the game's unused rows are ignored when the sorter works out which words are item names. Second,
a few places that choose a chest by its free room did not look at its name at all: the Storage Terminal putting a stack back, the
stacks that building and crafting bring from your other bases, a stack the sorter took out for a moment and could not put back where
it came from, and the places that hold fuel cells for the Vehicle Service Crane. They now skip a label chest and a Dump. A stack
still goes back to the chest it came from, and the Storage Terminal now writes a line in UE4SS.log when it puts a stack anywhere
else. One thing the sorter cannot prevent: when a Recycler's output is full, the game itself sends the rest into the first chest it
finds, a label chest included, and the sorter leaves what the game put there alone.

**New in 1.9.0: Blacklist and Trash chests.** A storage container named **Blacklist** lists items by example: the sorter never
moves an item of a kind that is inside it out of the chests of any base, not even out of a Dump. A container named **Trash**
(or **Trashlist**) lists items to throw away: every item of those kinds that the sorter finds in a base's chests, Dump and
machine outputs goes into that base's Trash Bin and is recycled. Quick Deposit on a Storage Terminal or a Dump follows the
lists too. The items inside the list chests are only examples, so while you craft or build they wait in your bank, because
the game would otherwise use them up, and they come back to the same chest and slot a moment after you stop ("Blacklist and
Trash chests", below). The new setting "Blacklist and Trash chests" switches it all off. Two more changes come with it. First,
the favorites that Quick Deposit sets aside for the fraction of a second it takes now wait in your bank, not in your trading
inventory, which holds only ten items, so more than ten favorites no longer fail. Second, a fuel that a Trash chest names is
trashed and no longer fed to the machines in the same round. UE4SS.log says what the lists do, only when something changes.

**New in 1.8.3:** the build preview of the Vehicle Service Crane shows the whole crane. Before, the game's preview drew only the base,
so you placed the arm, the claws and the three props blind. Now they are drawn beside it as green see-through shapes that turn and move
with the preview, and they disappear when the game refuses the spot (for example "Not enough support") and come back when it accepts it. A crane you
just placed can lack its arm for up to a second. This needs WiseCore 1.1.3 or newer; the chest lid on a piece you are moving with
the build tool is gone too, which is also WiseCore 1.1.3's change. Nothing else changed.

**New in 1.8.2:** two changes, both about the files WiseCore carries. First, the title lines the sorter writes on its pieces (the
Storage Terminal's, the Trash Bin's and the sorter's own) show a change at once, where before a new title appeared only after you
looked away and back. Second, the sorter no longer ships its own copies of the Lua files several of our mods use (the native helper's
Lua side, the settings upgrade and the Mod Settings link): it reads them from WiseCore, so it needs WiseCore 1.1.2 or newer. Nothing
else changed.

**New in 1.8.1:** where your world builds for free (the building cost multiplier is 0), the sorter no longer brings
materials from your other bases when you pick a piece to build, because nothing is needed. The same goes for crafting
where your world's crafting cost is 0. Before, it brought the full price anyway. Nothing else changed.

**New in 1.8.0:** three changes. First, the sorter keeps the Portal Consoles of the Portals mod full of Spice Residue, their
fuel, under the same "Refill generators" setting as the generators ("Refill generators", below). Second, the mod no longer has
a DLL of its own: it uses the native helper that comes with WiseCore, so it needs WiseCore 1.1.0 or newer. Third, the sorter
looks up the game's data tables again every time it uses one, instead of keeping it: the game replaces its tables when you
travel to another map, and using a table the game has already freed can crash it.

**New in 1.7.2:** the key on the Favorite line is the game's picture of the key inside storage, refinery and fabricator
windows too. In 1.7.1 it still showed as plain text, like "[Y]", in those windows. Nothing else changed.

**New in 1.7.1:** the key on the Favorite line is the game's picture of the key every time you open the inventory. Before,
it was the picture only until the game freed it, and from the second opening on the line showed the key as plain text,
like "[Y]". Nothing else changed.

**New in 1.7.0: favorite items.** Hold the mouse over an item in your inventory and press **Y** (you can change the key):
the list of actions under the tooltip gets a **Favorite** line, which reads **Unfavorite** once the item is marked. A
favorite is never moved by Quick Deposit (the game's own on a chest, or the Terminal's and the Dump's) and the Recycler
window and a vendor's Sell window do not list it ("Favorite items", below).

**New in 1.6.0: Quick Deposit on the Storage Terminal and the Dump.** The game's Quick Deposit (F on a chest) puts away
the stacks of your backpack that match what that chest holds. On a Storage Terminal or a chest named **Dump** it now
puts away every stack whose item *any* storage of your network holds, each where the sorter would put it ("Quick
Deposit", below).

**New in 1.5.2:** when the crafting window's counts can't be written (the sorter checks the game's count table before
touching it, and leaves it alone if it isn't as expected), `UE4SS.log` now says so every time a window opens, not only the
first time, and shows the table as it is: its header, the free slots and the free list, the game's own counts and what the
sorter has written to it. Nothing else changed.

**New in 1.5.1:** the vehicle service no longer waits to refuel a Carrier Ornithopter's Cargo Container (it has no fuel tank).

**New in 1.5.0: the Vehicle Service Crane.** A crane in your base (a build-menu piece, in the WiseCore tab) keeps your
parked vehicles in shape: after each trip it repairs them with Welding Wire from the base's storage, restocks their
rocket launchers and refuels them with the base's Vehicle Fuel Cells ("Vehicle Service Crane", below).

**New in 1.4.1: the Ice Refinery** is emptied like the other refineries (a refinery output goes to the generators and
coolers first, then to the storages).

**New in 1.4.0: the Ice and Blood storages.** The six specialized storages (Ammunition Chest, Medical Storage Bin,
Mineral Vault, Salvage Locker, Sand Silo and Schematic Archive) come before every name and category: an item one of
them can hold goes there, and nothing else ever does ("Where an item goes", below, lists what each takes). A base
without them sorts as before. The new Rapid Refinery is emptied like the other refineries.

**New in 1.3.1: deathstills no longer shuffle corpses.** A deathstill whose base has its water storage full is paused
and refuses every corpse; the sorter used to lift a corpse out of storage for it every 30 seconds, and now and then one
could not go back and stayed in your backpack. Paused deathstills are left alone until some water is used, and a corpse
that is refused goes back to a storage (the one it came from, else another with room) or, if none will take it yet,
waits in your backpack and is put away as soon as one does.

**New in 1.3.0: a search box in the Storage Terminal.** Type a few letters under its title and only the stacks whose
name has them stay in it ("fuel" shows every fuel; "iron ore" needs both words); clear it (the X) and everything is
back.

**New in 1.2.1:** a dot in a storage's name counts as a space ("Granite.Basalt" is two keywords); a dash or apostrophe still
keeps its word whole.

**New in 1.2.0:** the Isotope Generator (Isotope Fuel) and the Industrial Cooling System (Processed Ice, its own setting)
are refilled too.

**New in 1.1.0: generators, deathstills and scrap.** The sorter keeps its base's generators, wind turbines and
windtraps filled from its storage, gives idle deathstills a corpse, and sends the base's scrap
to a Trash Bin to be recycled (below). Each can be switched off.

**New in 0.8.0: every base's storage, everywhere.** Building and crafting in one base take what they lack from your
other bases' chests, and the new **Storage Terminal** shows the storage of all your bases in one window (below). No
sorter needed for these.

A buildable **Storage Sorter** that keeps its base's storage sorted. Build one anywhere in a base. Every few seconds it
moves the stacks in the base's outputs into its storages, by the names you give them, and gathers each item where it
belongs. No interaction needed: looking at it shows its name, its look and its status ("Sorting: 12 stacks moved",
"Sorting is off", "Not in a base").

**Looks:** **E** opens a window with a picture of each look; click one to choose it: the container it is built as, or one of 129 characters
standing there, playing a standing idle (Arena Crowd, Arena Watchers, Atreides, Harkonnen and Imperial civilians, natives,
smugglers, traders...). Renaming it in **Manage** (hold F) gives it a name: Alfred. Each sorter keeps its look (in
`looks.txt`), also when you move it. The look is display only: the sorter itself stays where it is, solid, with its
prompt.

**Storage report:** hold **E** on the sorter for a report of its base's storage. It opens in a window: one line per storage
name, with the volume used and held by all the storages of that name. Close it with its Close button or Escape. For example:

```
Corpses                 3375/4000 (84%)
Iron                    1875/4000 (47%)
Spice-Infused           6021/8000 (75%)
Raw Resources          5571/20000 (28%)
Tools                     155/4000 (4%)
Uncategorized             0/32000 (0%)
```

Item names come first, then parts of item names ("Iron"), categories, parts of category names ("Tools"), your own names
("Misc"), and the default storages last as "Uncategorized". Each storage counts under its own name only (Iron Ore in
"Iron" isn't added to "Raw Resources").

Needs **WiseCore** (1.1.9 or newer; the sorter and the bin are WiseCore pieces, in its build tab) and the WPS
launcher's UE4SS. Single-player. It no longer needs NBS Core. **Updating from 0.5.x:** sorters and bins placed with
0.5.x are NBS pieces; dismantle them before updating (with NBS Core still installed), then build them again.

**Updating from 0.1.0:** dismantle every Storage Sorter first (0.1.1 and later build it on a different base piece, so
that looking at it shows its name), then update, restart and build it again. From 0.1.1, just update.

## Building with every base's storage

The game builds from storage only in the base you build in: inside its land claim, a piece's materials come from your
inventory and that base's chests. With this mod, **your other bases' storage counts too**: pick a piece to build, and
whatever this base and your inventory lack for it is brought from your other bases' chests and storage containers
into this base's storage, at once (a quarter of a second). The game's own "Required Materials" then shows it, and
building takes it as always. A Communinet message says what came from where:

```
Brought from your base 2.7 km away, for the Spice-Powered Generator: 8 Advanced Machinery, 28 Silicone Block, 42 Spice Melange
```

- **How much:** for structures (walls, foundations, roofs...), enough for 100 pieces (the "Bring materials for" setting),
  topped up again when fewer than half that many are left, so Better Building areas and long walls never wait. Placeables
  (fabricators, generators, refineries...) get exactly what one more needs. The amounts are the game's own: the build
  table's cost times your world's building cost multiplier. When your world builds for free (the multiplier is 0),
  nothing is brought, because nothing is needed.
- **From where:** every other base you may build in, the one holding the most of an item first, its biggest stacks first.
  Only chests and storage containers: never refinery outputs, vehicles or Trash Bins. Neither base needs a Storage Sorter.
- **To where:** this base's chests and storage containers that the game builds from, onto a stack of the same item when
  one has room, else into a free slot; if this base has no room (or no storage yet), your backpack.
- **When:** only while a piece is out and its preview stands inside a base you may build in, the same rule as the
  game's own build from storage. Outside a claim nothing is brought.
- **Nothing is ever left in between.** A part is split off in your trading inventory (as the sorter merges) and the rest
  goes straight back. Storages take what the game's own windows let them (your world's inventory volume multiplier:
  a "4000" container holds 40,000 at 10), and if one still refuses, the rest goes into another storage of that base. If the game refuses a step (no room, a full stack), what was moved goes back to its base, or into this
  base or your backpack. UE4SS.log lists every stack brought: `[StorageSorter] brought: 28 Silicone Block
  from your base 2.7 km away ("Refined Resources") to Chest, for the Spice-Powered Generator`.
- What your other bases don't have is said once ("Not enough Spice Melange in your other bases"), then looked for again
  every 30 seconds. A base is named by its Sub-Fief Console's name (rename it in Manage), else by how far it is.
- Switch it off with "Build with every base's storage".

## Crafting with every base's storage

At a fabricator or refinery in one of your bases, **the window counts what all your bases hold** (the personal crafting window of
the player menu, which has no station, is left alone): the numbers in
brackets, Craft, Craft Amount and Max, and the recipe list (recipes you can make from any of your bases are no longer
red). **Order the way you like**, by keys or clicks: a second after you pick a recipe (at once when you click a button
or open Craft Amount), what this base lacks for the most the window allows is brought here from your other bases,
whole stacks. They stay while the window is open, so switching between recipes that use the same materials moves
nothing; when you close the window, what you didn't use goes back to where it came from.

- **Max counts every base too**, so on a cheap recipe it can mean hundreds of crafts (with your world's instant crafting,
  all at once). Use Craft Amount when you want a few.
- **Water is not brought:** a station takes it from its base's cisterns, and Max stops at what they hold.
- **Nothing ends up in the wrong base.** A brought stack goes where this base has none of that item when it can; if it
  joins this base's own stack, only the brought part goes back (crafts use the brought part first). Each stack brought
  is written to `craftloans.txt` (the mod's folder) before it moves; if the game crashes or you quit with the window
  open, the next session sends those stacks home.
- Recipes the game blocks for another reason (a unique schematic out of charges) bring nothing.
- When your world's crafting cost is 0, crafting is free, so nothing is brought for a recipe.
- The game itself does the crafting and checks every order against the real items: an order your bases can't pay does
  nothing, as in the game.
- What is counted is what the game counts: this base's storage and your backpack (not your hotbar), plus your other
  bases' chests and storage containers. The crafted item's own "Owned" count is the game's, untouched.
- Off with "Craft with every base's storage".

## Storage Terminal: every base's storage in one window

The mod's third buildable (WiseCore build tab, Storage section; 20 Aluminum Ingots, 10 Iron Ingots). **Open it, and
every stack of every chest and storage container of all your bases comes into it**, in the order of the items' names,
in the game's own storage window. Take what you need, put things in, as with any chest. **Close it, and each stack goes
back to the storage it came from** (if that one is too full: another storage of the same base). What you put in goes to
the terminal's own base.

- **Search:** the game's own search box sits under the terminal's title, right before the items. Type, and after a
  moment the terminal sends the stacks that don't match back home and gathers the ones that do: every word you type must
  be part of the item's name, in any order ("fuel cell" finds Fuel Cells, "ore" every ore). It is the terminal itself
  that changes, so what you see is what is in it. The X empties the box and everything comes back; every opening starts
  with an empty box. Typing in it takes no key from the window, also with the mouse over an item. Stacks you put in
  while a search is on stay where you put them.
- Looking at it shows its status: "Every base: 322 stacks from 58 storages in 2 bases" while open ("Search "fuel": 3
  stacks" with a search), "Putting things back: 40 stacks left" for a moment after closing.
- It holds 600 stacks. If your bases hold more, the rest stays where it is (the title says how many).
- Nothing gets lost in a crash: where each stack came from is written to `terminal.txt` (the mod's folder) before it
  moves, so a stack still in the terminal after a reload goes home the next time the terminal is seen closed. What
  fits nowhere (its base is full) stays in the terminal, said once, and is tried again every minute.
- **Quick Deposit:** F on the terminal (or on a Dump) puts away what your backpack holds of anything the network holds
  ("Quick Deposit", below).
- Don't dismantle a terminal while it holds anything: close it and let it empty first.
- Building and crafting don't take from it (it is not part of the base's shared storage), and the sorter leaves it alone.

## Quick Deposit on the Terminal and the Dump

The game's own Quick Deposit (look at a chest and tap **F**, or the key you set for it) moves the stacks of your backpack
that match what that chest holds into it. **On a Storage Terminal, and on a storage named Dump, it takes every stack of
your backpack whose item any storage of the network holds**, and puts each one where the sorter would: the storage
named for it, else one that holds it, filling storages to the brim and splitting a stack when it has to.

- **The network:** every base you own for a Terminal; the Dump's own base for a Dump (a Dump works only in a base with
  a Storage Sorter, like its sweeping). A Terminal puts what it takes into its own base.
- **Only your backpack.** Your hotbar and what you wear are never touched, as with the game's own Quick Deposit.
- **A stack stays in your backpack** when no storage of the base can take it (no room, or no storage whose name takes
  it); a message says how many stayed. Tap F again after making room.
- The game's own deposit still happens first, into the Terminal or the Dump itself (usually nothing: a Terminal is
  empty when closed, and a Dump is emptied by the sorter within seconds).
- Example: your backpack holds 40 Iron Ingots, 30 Copper Ingots and 10 Granite Stone. A Storage Terminal stands in
  base A. Base A's chests hold Iron Ingots, base B's chests hold Copper Ingots, and nothing holds Granite Stone. You tap F
  on the terminal: the 40 Iron Ingots go to the chest in base A that holds them, the 30 Copper Ingots also go into
  base A (the sorter's rules pick the chest, because a terminal puts away into its own base), and the 10 Granite Stone
  stay in your backpack. Tapping F on a Dump in base A would put away only the 40 Iron Ingots, because a Dump looks at
  its own base only.
- Off with "Quick Deposit on the Terminal and Dump" (the game's own Quick Deposit is then all you get).

## Favorite items

Hold the mouse over any item of your inventory (a weapon, a piece of armor, ammunition, a consumable, anything) and press
**Y**, or the key you set in "Favorite key". The tooltip's list of actions, where the game shows "X Drop Item" or "Split",
gets a line **Favorite**; once the item is marked it reads **Unfavorite**, and pressing the key again takes the mark off.

- **The mark belongs to the item, not to its slot.** Moving the item to another slot, or to another inventory and back,
  keeps it marked, and so does closing the game: the game tells every item apart by a number of its own, and the mark is
  kept in that number in `favorites.txt` in the mod's folder (the launcher keeps it when the mod updates).
- **Splitting a stack:** the part that stays where it was keeps the mark, and the new part starts without one.
- **Quick Deposit leaves favorites alone**, the game's own (look at a chest and tap F) and the Terminal's and the Dump's.
  The game's own deposit cannot be told to skip an item, so for the fraction of a second that it takes the mod sets your
  marked backpack items aside in your bank and puts them back in their own slots. Your hotbar and what you
  wear are never touched, and never set aside. If the bank is full, a message says how many favorites could
  not be set aside. Should the game close in that moment, the items are put back the next time you load a world.
- **The Recycler window and a trader's Sell window do not list favorites**, so they cannot be recycled or sold by mistake.
  The Sell window also lists what is in your hotbar and what you wear; a favorite there is not listed either.
- Example: your backpack holds two Maula Pistols, and the chest in front of you holds a Maula Pistol. You mark one of
  your pistols. You tap F on the chest: the pistol without the mark goes into the chest, and the marked one stays in its
  slot.

## Blacklist and Trash chests

Two kinds of chest tell the sorter about items by example. Put one item of a kind into such a chest, and every item of that
kind is affected, wherever it is in your bases. A kind is an exact item: a Healkit and a Healkit Mk2 are two kinds.

- **Blacklist.** A storage container named exactly **Blacklist** (any capitals) lists items the sorter must leave alone.
  An item of a listed kind is never moved out of the chests and the Dump of any base where it is. The sorter still puts
  other things around it.
- **Trash.** A storage container named exactly **Trash** or **Trashlist** lists items to throw away. An item of a listed
  kind that is in a chest, in the Dump or in a machine's output of a base is sent to that base's Trash Bin (the one
  nearest a Recycler, as for scrap) and recycled. A base with no Trash Bin, or whose bin is full, keeps those items where
  they are, and the log says so once. An item the Recycler cannot recycle stays in the bin until you take it out.
- **Several chests, several bases.** Chests of one kind are joined, in every base you may use, and the lists apply to every
  base with a sorter. A kind named by both lists counts as blacklisted, because nothing is thrown away on a doubt.
- **The items in the list chests are only examples.** The sorter never sorts them or sends them anywhere else, and never
  puts anything else into these chests. The Storage Terminal and the bringing of materials from other bases leave them
  alone too.
- **Quick Deposit** (F on a Storage Terminal or a Dump) counts the list chests as holding their items. A stack of a trash
  kind goes into the base's Trash Bin instead of where it would belong. A stack of a blacklisted kind goes where that item
  already is, the Dump included, the chest holding most of it first. When nothing holds it, a Dump takes it into itself and
  a Terminal puts it where the sorter would. A stack stays in your backpack when nothing can take it, and a message says so.
- **While you craft or build, the examples wait in your bank.** The game pays building and crafting from the chests of the
  base, so it could use up the one Healkit that marks a kind. While a crafting window of a base is open, or a piece is picked
  for that base, the items of that base's list chests are moved to your bank, and they go back to the same chest and slot a
  moment after you stop. The lists stay in force meanwhile. If the game closes in that moment, the items are put back the
  next time you load a world (`parkedlists.txt` in the mod's folder is the record).
- Example: a chest named Blacklist holds 1 Healkit and 1 Light Dart, a chest named Trash holds 1 Healkit Mk2, your Dump
  holds 30 Healkits, 12 Healkit Mk2 and 40 Light Darts, and a chest named Consumables holds 200 Light Darts. The 30
  Healkits and the 40 Light Darts stay where they are, because their kinds are blacklisted, and the 12 Healkit Mk2 go to the
  Trash Bin. With 4 Healkits and 20 Light Darts in your backpack, Quick Deposit on the Dump puts the 4 Healkits into the Dump
  and the 20 Light Darts into Consumables, the chest that holds the most of them.
- Off with "Blacklist and Trash chests": the chests are then ordinary chests again.

## Generators, deathstills and scrap

In every base with a Storage Sorter, each round (every 10 seconds):

- **Generators are refilled** from the base's storage (refinery outputs first, then the smallest stacks), to the brim,
  whenever one has room:

  | Machine | Gets |
  |---|---|
  | Wind Turbine Omnidirectional | Low-grade Lubricant |
  | Wind Turbine Directional | Industrial-grade Lubricant |
  | Windtrap | Standard Filter, Makeshift Filter |
  | Large Windtrap | Advanced Particulate Filter, Particulate Filter |
  | Fuel-Powered Generator | Fuel Cell |
  | Spice-Powered Generator | Spice-infused Fuel Cell |
  | Isotope Generator | Isotope Fuel |
  | Portal Console (from the Portals mod) | Spice Residue |
  | Industrial Cooling System | Processed Ice ("Refill cooling systems", a setting of its own) |

  Where a machine takes two, **Best quality first** (on) puts the better one in first, and the other only when the
  base has none of the better one left; off, the other way round. "To the brim" is the game's own count: a Directional
  Wind Turbine holds 499 lubricant (500 is a hair over its 100 volume).
- **Deathstills get corpses:** a Fremen Deathstill or Advanced Fremen Deathstill with no corpse in it gets one from the
  base's storage, wherever you are (not while the base's water storage is full: the deathstill is paused then and
  takes none). The game takes a corpse only from your backpack and only with you next to the
  deathstill (as the Recycler recycles only for a player next to it), so for that one instant your character stands
  next to the deathstill: the corpse goes into your backpack, the deathstill's own Deposit takes it, and you are back
  where you were, in the same frame (nothing is drawn in between). Not while you sit in a vehicle: then it waits until
  you are on foot. Needs a free backpack slot and 75 volume; a corpse the deathstill doesn't take goes straight back
  to a storage (the one it came from, else another of the base with room; right after a game loads, a storage holding
  more than the game's default limits allow takes nothing for a few minutes, so a corpse may wait in your backpack until
  one does), and that deathstill is asked again 30 seconds later.
- **Scrap is recycled:** Scrap Aluminum, Scrap Duraluminum, Scrap Iron, Scrap Steel, Scrap Plastanium, Chromium Scraps,
  Salvaged Plastic, Scrap Textile Shipment, Scrap Military Cache, Scrap Specialty Kit, Scrap Service Parts and Scrap
  Machinery go from the base's storage into one of its Trash Bins (the one nearest a Recycler; never one you have
  open). The bin recycles scrap without being opened and closed (only scrap: anything else still waits for that), as
  soon as you are next to its Recycler. With no bin, or the bin full, scrap is sorted as usual.

These work whether sorting is on or off. UE4SS.log lists them like the sorter's moves: `[StorageSorter] split and
merged: 1 Industrial-grade Lubricant from "Fuel" to Wind Turbine Directional`, `deposited: 1 Corpse from "Corpses" in a
deathstill`.

## Parked vehicles

A vehicle parked in a base with a sorter is **unloaded once after each trip**: when you get out of it (or a Carrier
Ornithopter sets its Cargo Container down) and it stands still in the base for a few seconds, its cargo goes into the
base's storage like a refinery's output, by the same rules. What you load into it afterwards stays, ready for the next
trip, until you drive it (or it is carried) again.

- Every vehicle with a cargo module counts: sandbike, buggy, sandcrawler, light and assault ornithopters, the Carrier
  Ornithopter's Cargo Container. A gun's ammunition is in an inventory of its own and is never taken.
- "In the base" is the game's own base area: the totem's claimed plots.
- A vehicle the sorter sees for the first time (when the world loads, when you come back to the base, a new one) is
  left as it is: what is in it may be packed for a trip. Unless someone sits in it or a carrier carries it: then it
  is arriving. (0.7.0 unloaded vehicles parked at load: the game makes them seconds after the world.)
- Stacks that fit nowhere stay in the vehicle (logged), and nothing more is taken from it until its next trip.
- Switch it off with the "Unload parked vehicles" setting.

## Vehicle Service Crane

Build a **Vehicle Service Crane** (WiseCore tab, Storage: 50 Iron Ingots, 20 Complex Machinery, 5 Particle
Capacitors, 10 Advanced Servoks and 1000 Welding Wire) in a base that has a Storage Sorter, and every vehicle parked in
that base is served once after each trip, wherever the crane stands in it:

- **Repair.** Welding Wire from the base's storages repairs the vehicle: one wire at a time on the most damaged part
  (a wrecked part counts as the most damaged), until the wires or the damage run out, so that when the wires run out
  every part at least works. A wire restores 25 points of durability (the torch's own). Nothing has to be in your
  inventory, and no torch: the mod takes the wires out of the storage and sets the durability. It does not wear the
  vehicle's maximum durability down, as the welding torch does. It needs you on foot and nobody in the vehicle.
- **Ammunition.** A vehicle's gun is topped up with what it fires, and nothing else, from the base's storages:

  | Gun | Ammunition | How many |
  |---|---|---|
  | rocket launcher (buggy, light and assault ornithopters) | Rockets | "Rockets per vehicle" (250) |
  | the Regis Tank's flamethrower | Incendiary Gel | "Incendiary Gel per tank" (1000) |
  | the Regis Tank's dart gun, the normal and the unique one | Heavy Darts | "Heavy Darts per tank" (1000) |

  For example, with 1000, a tank whose dart gun comes back with 340 Heavy Darts gets 660 more. The Regis Tank is a mod of its
  own. Each number is one stack of an unmodded game.
- **Fuel.** The game's own refuel, with the Vehicle Fuel Cells of the base's storages: the cell with the least fuel
  first, one after the other, until the game says the tank is full or the cells run out. Your own fuel cells (your
  emergency fuel) are never used: while it works they are kept in a storage of the base, and they are back in the
  same backpack slots when it is done (a short list of them is written to `fuelcells.txt` first, so that a crash
  cannot lose them: the mod puts them back at the next start). If no storage of the base has room to keep them, it
  waits. It needs you on foot, takes a few seconds a cell, and never touches your bank. A vehicle you left with a
  full tank is not refuelled. The mod never assumes a fuel capacity (augments change it): the game says when it is full.
- Whatever the base cannot give (no wires, no ammunition, no fuel cells) is tried again every round, so it happens once
  the stock arrives.
- **Its build preview shows the whole crane.** The game's own preview of the piece shows only the base, so while you hold the
  crane out to place it, the arm, the claws and the three props are drawn beside it as translucent green ghosts (the same
  look as the Elevator's car preview), laid out from the list that builds the placed crane, so the preview is the crane. The
  ghosts turn and move with the preview, and hide when the game's preview is hidden or refuses the spot (the game's own
  "Not enough support" and the like: they go after a quarter of a second, and come back when the game accepts the spot). A crane just placed
  can lack its arm for up to a second (the next scan adds it). Needs WiseCore 1.1.3's
  `ghost.lua` and its `previewMeshes` (the log says `WC_VehicleCrane: 5 of 5 preview mesh(es) ready for ghosts`); without
  them the preview shows the base only, as before. Code: `Scripts/cranepreview.lua`.

## Trash Bin

The mod's second buildable (WiseCore build tab, Storage section): a canister to throw things in. **Close it, and a
Recycler of the base recycles what is inside**, so the Recycler's own window is never needed.

- **Build it next to a Recycler**, within a few metres. The game recycles only for a player standing near the
  Recycler, so closing the bin there recycles at once. A bin farther away keeps what you put in, and recycles it the
  next time you are next to a Recycler of that base.
- **Only what the bin held when you closed it** is recycled, and nothing moves while its window is open. Anything that
  gets into it another way (another mod's deposits, items left in it from before a reload) waits until you have opened
  and closed it again.
- **Fast:** closing the bin is noticed within a tenth of a second, and the stacks follow one another as fast as the
  Recycler takes them (up to five every tenth of a second).
- Each stack goes into your backpack for a moment and the Recycler's own "Recycle Stack" does the rest, so it needs a
  free backpack slot (and room for that stack). **What the Recycler won't take goes back into the bin** and stays
  there; it is offered again once you open and close the bin, or after 10 minutes. When the Recycler's output is full,
  the bin waits, and a Storage Sorter in the base sorts at once to empty it.
- What the Recycler makes lands in its output, as usual; a Storage Sorter in the base empties it into your storage.
- It holds what a Medium Storage Container holds (100 slots, 4000 volume) and isn't part of the base's shared storage:
  crafting never takes ingredients from the trash.
- Looking at it shows its status: "Recycling: 3 stacks to go", "2 stacks the Recycler won't take", "1 stack waiting:
  no room in your backpack", "1 stack waiting: the Recycler is switched off"...
- Costs 10 Granite Stone and 5 Iron Ingots, unlocked together with the basic storage container. It works whether
  sorting is on or off. UE4SS.log lists what it recycled: `[StorageSorter] recycled: 1 Radiation Shielded Latticing
  from Trash Bin`.

Tested in game (0.5.0): 11 stacks recycled in 0.24 s (each request is handled when sent, back to back), the output
sorted away by the sorter. 0.5.0's bin could only be built with No Placement Block on: its placement box reached the
floor, which then blocked it (0.5.1 starts the box 10 cm up, like the game's own; the sorter's too). The sorter now
sits in the build menu's Storage section (it was under Special). The canister has no collision of its own, so the
construction tool aimed through the bin at what stood behind it: 0.5.2 gives every placed bin a box the canister's
size (solid, and the tool can pick it to move or dismantle it).

## What it sorts

- **Emptied, never filled:** Recycler, Small/Medium/Large Ore Refinery, Small/Medium Chemical Refinery, Spice
  Refinery, Medium/Large Spice Refinery, Rapid Refinery, Ice Refinery (their output; the Recycler's one inventory is its output), any storage
  named **Dump**, and the sorter's own hidden storage (other mods can put items there; 0.4.2 and earlier left them
  stuck).
- Trash Bins are left to themselves (scrap goes into them with "Recycle scrap": above).
- Generators, wind turbines, windtraps and Portal Consoles are only ever filled, with what they burn ("Refill generators": above). The sorter never takes anything out of a Portal Console.
- **Filled and sorted:** Chest, Small Storage Container, Storage Container, Medium Storage Container, and the six
  specialized storages of Ice and Blood (they take only what they can hold: "Where an item goes").
- Everything else (your inventory, vehicles, generators, fabricators...) is left alone, and so is every other base:
  a sorter only serves the base whose totem it stands in. (Building is another matter: see "Building with every
  base's storage".)

## Where an item goes

Rename storages in **Manage → General Settings**. A name is read as keywords, side by side (a dot counts as a space; a dash or apostrophe stays in its word, so "Spice-infused" is one word):
words that belong together count as one ("Iron Ingots", "Power Packs", "Light Armor"; "Granite Basalt" is two). Each
keyword is one of three things:

- **An item's name:** that item only. "Fuel Cells" takes Fuel Cells, never Large Vehicle Fuel Cells. Tiers, sizes and
  grades don't count, so "Healkits" takes Healkit Mk2 too, "Vehicle Fuel Cells" takes the small, medium and large
  ones, and "Drillshot FK7" the Regis one. A storage named with them wins: "Healkit Mk2". Schematics don't count as
  item names (many share a real item's name), so "Sandbike" takes the sandbike parts.
- **A category's name:** that category (see the list below). A name that is both an item's and a category's takes
  both: "Cutteray" takes the Cutteray and its tiers, and every other cutteray (Kynes's, Tarl's), but not the Buggy
  Cutteray, which is a vehicle part.
- **Anything else:** part of item names ("Iron" takes Iron Ore and Iron Ingots; "Knives" the Jolt-knife; a hyphenated
  word is one word, so "Spice-infused" takes spice-infused materials only), and part of category names ("Tools" takes
  every kind of tool, "Resources" the raw and refined ones, "Blades" short and long blades).

**Every language of the game works.** Name your storages in the language you play in. The mod reads the item names in
that language, and it knows the names the game gives to its categories there. Plurals, capital letters, tiers and
grades don't count, as in English. For example, with the game in Russian, a storage named "слиток" or "Слитки" takes
every ingot, "Железный слиток" takes only Iron Ingots, "Аптечка" takes every Healkit, and "Боеприпасы" takes all the
ammunition. In German, "Barren" takes "Eisenbarren". In Chinese, "铁" takes "铁锭". Items go by the name your game shows,
so "Iron" takes nothing in a Russian game. The English category names below ("Ammo", "Tools") work in every language.
The mod reads the item names once, so restart the game after you change its language.

**The special chests have a name in every language too.** The English names Dump, Blacklist, Trash and Trashlist work in
every language, and each language has its own names for them in the table below. The names of a language work only while
your game is in that language, and the whole name must match (capital letters don't matter). For example, in a Russian
game a storage named "Свалка" is a Dump, and "Мусор Ивана" is a name of your own. If you already have a chest with one of
these names, it becomes a special chest. A chest named "Мусор" then lists items to throw away, so rename it first if you
only use it to keep things.

| Language | Dump | Blacklist | Trash | Trashlist |
|---|---|---|---|---|
| Deutsch | Ablage | Schwarze Liste | Müll | Müllliste |
| Français | Vrac | Liste noire | Poubelle | Liste poubelle |
| Español | Volcado | Lista negra | Basura | Lista de basura |
| Italiano | Scarico | Lista nera | Spazzatura | Lista spazzatura |
| Polski | Zrzut | Czarna lista | Śmieci | Lista śmieci |
| Українська | Звалище | Чорний список | Сміття | Список сміття |
| Русский | Свалка | Чёрный список | Мусор | Список мусора |
| Português (Brasil) | Despejo | Lista negra | Lixo | Lista de lixo |
| Türkçe | Boşaltma | Kara liste | Çöp | Çöp listesi |
| 简体中文 | 待整理 | 黑名单 | 垃圾 | 垃圾清单 |
| 繁體中文 | 待整理 | 黑名單 | 垃圾 | 垃圾清單 |
| 한국어 | 미분류 | 블랙리스트 | 쓰레기 | 쓰레기 목록 |
| 日本語 | 未整理 | ブラックリスト | ゴミ | ゴミリスト |

**Specialized storages come first.** The Ice and Blood storages hold only some items, by a rule of the game's own (the
sorter reads it from the game's data, so it follows the game's updates). When your base has one, it beats every name
and category: an item it can hold goes there, and nothing else is ever put in, not even as the last resort. Its name
doesn't matter (one you gave a name of your own, "Misc", is yours: left alone, like any storage). What is in it
stays, since the game let it in. When it is full, the rest follows the list below. Two of one kind (two Mineral
Vaults) gather each item in the one holding more of it.

| Storage | What the game lets it hold |
|---|---|
| **Ammunition Chest** | everything tagged as ammunition (Light Darts, Heavy Darts, Missiles, Rockets, Incendiary Gel), Welding Wire and Survey Probes |
| **Medical Storage Bin** | Healkits (all tiers), Iodine Pills, Thermo-caps (Potent too), Thermal Stabilizers, Vials of Pestilent Mien |
| **Mineral Vault** | Aluminum, Carbon, Copper, Iron and Titanium Ore; Aluminum, Chromium, Copper, Duraluminum, Iron, Plastanium and Steel Ingots; Chromium Mass and Scraps, Cobalt Paste, Stravidium Fiber and Mass, Erythrite and Jasmium Crystals, Silicone Block, Salvaged Metal, the Scrap Aluminum, Duraluminum, Iron, Plastanium and Steel, Deuterium, Granite and Basalt Stone |
| **Salvage Locker** | the 77 components the game tags as crafted resources or loot components: Servoks, machinery, pumps, thermocores, plates, blade and gun parts, fabrics, regulators, the Spice-infused dusts, Schematic Patterns, Scrap Machinery and the other scrap kits... |
| **Sand Silo** | Spice Sand, Spice Residue, Flour Sand, Spice Melange |
| **Schematic Archive** | every schematic the game tags as one (639); a few untagged schematics (38 of them, "Healkit", "Chromium Buggy Schematic"...) are not accepted by it, so they follow the names |

(Read live 2026-12-07 from the game's `DT_ItemTableContainerItems`: an item is taken when its template is listed or it
has a tag inside a listed one: `Items.Ammo`, `Items.Consumables.Health`, `Items.RawResources.Metal`,
`Items.CraftedResources` and `Loot.Component`, `Items.Schematics`.) With "Recycle scrap" on, scrap still goes to the
Trash Bin first; what the bin can't take yet waits in these storages (the Mineral Vault takes the metal scrap, the
Salvage Locker the scrap kits) and goes in when there is room.

Everything else, best first:

1. A storage named after the item, the one named with its tier first.
2. A storage whose name is part of the item's name. Then the word found first in the item's name wins ("Iron" over
   "Ingots" for Iron Ingots), then a storage with that one word ("Iron" over "Granite Basalt Iron").
3. A storage named after its category, the most specific first ("Light Armor" over "Armor", "Sidearms" over
   "Weapons").
4. A storage whose name is part of a category's name ("Tools").
5. A storage with its **default name** ("Medium Storage Container", or never renamed): whatever fits nowhere above,
   and the excess.

**Storages fill to the brim.** When the best storage is full, the rest goes to the next one down the list, the stack
split as needed, down to the default ones. Among equals, the storage already holding the item wins.

**A named storage keeps only what its name takes;** anything else in it is sorted out. Stacks of one item in one
storage are merged into one. A name that takes nothing in
the game ("Misc", "Alfred", "My Stuff") is yours: that storage is never filled nor emptied, and nothing in the mod puts anything
into it (not the Storage Terminal, not building with other bases' storage, not Quick Deposit). Little words like "of" and "the"
don't count by themselves, so "Stuff of John" is yours too, although "Cup of Water" has an "of" in its name. Only items
you can hold count as names. The game's unused placeholder rows, its quest items and your character's skills do not
count, although the game keeps them all in its list of items. So a storage named "Important" is yours, although there is
a quest note called "Important Note for My Relief", and one named "Mine" is yours, although "Gravity Mine" is a skill.
Between storages, an item only moves to a storage that ranks strictly better for it, so nothing moves back and forth;
among default storages, smaller piles join the bigger one.

**A metal's name takes every item with that metal in its name.** A storage named "Iron" takes Iron Ore, Iron Ingots,
Spice-infused Iron Dust and Scrap Iron, and one named "Scrap Iron" takes only the scrap.

### Categories

The game's own (the ones its tooltips, fabricators and Exchange show), and a few extra names:

| Category | Also takes |
|---|---|
| **Garments** (also **Armor**, **Armour**, **Clothing**, **Clothes**) | Light Armor, Heavy Armor, Stillsuits, Radiation Suits, Social (casual clothes) |
| **Weapons** (not ammunition) | Melee Weapons (Short Blades, Long Blades), Ranged Weapons (Sidearms, Rifles, Scatterguns, Heavy Weapons) |
| **Ammunition** (also **Ammo**) | darts, missiles, Welding Wire |
| **Vehicles** (also **Vehicle Parts**) | One Man Groundcar (sandbike, treadwheel), Four Man Groundcar, Light Ornithopter (also **Scout Ornithopter**), Medium Ornithopter (also **Assault Ornithopter**), Carry-all (also **Carrier Ornithopter**), Sandcrawler |
| **Building Tools**, **Cartography Tools**, **Gathering Tools** (Cutteray, Static Compactor), **Hydration Tools** (Water Tool, Blood Tool), **Utility Tools** (Power Pack, Suspensor Belt, Shield), **Deployables** | "Tools" takes them all |
| **Consumables** | Healkit, food, drinks, pills |
| **Raw Resources**, **Refined Resources** | "Resources" takes both; the game counts Fuel Cells as raw |
| **Components**, **Fuel**, **Augmentations** (also **Augments**: weapon and garment mods), **Schematics** | |

"Spice" is no category (the game's Spice category is only spiced food and drink), so "Spice" takes Spice Melange,
Spice Sand and Spice Residue by name.

## What you'll see

- The first rounds reorganise the base's existing storage by these rules: up to 20 moves every 10 seconds.
- **Merging and splitting go through your trading inventory.** The game allows merging and splitting stacks without
  opening anything only in your own inventories. So a merge moves the target's stack and the incoming one into your
  player-to-player trading inventory (yours, with no volume limit, and unused in single-player), joins them there,
  and moves the result back; a split takes the stack there, splits off what fits, and puts the rest back. All in the
  same instant. Your backpack is not touched (it is only the fallback if the trading inventory is missing). If a last
  step ever fails, what is left there is sorted next round like a refinery's output.
- **When the game refuses a move** (it checks the room and the stack limits itself), UE4SS.log says so, and that item
  isn't sent to that storage again for five minutes or until the storage's content changes; the rest of the round
  goes on. Right after loading, the game's stack limits are its defaults for a few minutes (until WPS Stacks raises
  them), so some merges wait until then.
- **Loading another world** without restarting the game (back to the main menu and Continue, or travelling) is
  fine: the game numbers items anew at every load, so the sorter forgets what it knew about the last world's items
  and starts over. 0.4.1 didn't: after a reload it read items under the old numbers' names, armor as weapons and
  ammo as armor, and moved them by those names. 0.4.2 sorts them back.
- **At a map load, the sorter checks that the game is one it can read**, until the check passes (after that it is not made again).
  UE4SS.log then has its `ready` line. If the line ends with `NOT SORTING:` and a reason, the sorter's title says `Not sorting:`
  with the same reason, and nothing is moved. Until 1.9.3 the check was made once, while the game was still starting: when it came
  too early, the sorter and the Storage Terminal stayed off until the game was closed.
- UE4SS.log lists every move: `[StorageSorter] merged: 1428 Fuel Cell from Large Ore Refinery to "Fuel Cells"`.
- **The Blacklist and Trash chests write a few lines too, only when something changes** (never every round): when the lists
  change (`Blacklist and Trash chests: blacklist: 2 kinds, trash: 1 kind (blacklist +Healkit)`), when a Dump keeps a
  blacklisted stack (`Blacklist: 30 Healkit in a Dump stay where they are`, once for each), when the items of the chests are
  set aside and put back while you craft or build (names, how many, which base made it so, and whether any went to another
  slot), when one could not be put back and why, and when a base has no Trash Bin, or one with no room, for what the Trash
  chests name. If a kind leaves a list soon after its items were put back, the line says so: that is how an item used up by the
  game would show.

## Settings

`mod.ini`, the launcher's gear, the NBS Settings menu (F10), or Mod Settings (the game's Settings page, with
NckDotCom's Mod Settings installed). All apply at once. A launcher keeps your `mod.ini` when it updates the mod, so
at start the mod adds the settings a new version brings to it (from `mod.ini.default`, the version's own copy), keeping
your values; they show in the menus from then on (the launcher's gear: the next time it lists the mod).

| Setting | Default | |
|---|---|---|
| Sort | on | switch the sorter off without removing it |
| Unload parked vehicles | on | empty a vehicle's cargo once after each trip (above) |
| Vehicle service | on | a base with a Vehicle Service Crane repairs, restocks and refuels its parked vehicles (above) |
| Rockets per vehicle | 250 | how many rockets each vehicle's launcher is topped up to; 0 leaves them alone |
| Incendiary Gel per tank | 1000 | how much gel a Regis Tank's flamethrower is topped up to; 0 leaves it alone |
| Heavy Darts per tank | 1000 | how many darts a Regis Tank's dart gun is topped up to; 0 leaves it alone |
| Every (seconds) | 10 | how often it goes through the base |
| Moves per round | 20 | the most moves each time (a split stack counts once per part) |
| Log moves | on | every move in UE4SS.log (failures are always logged) |
| Build with every base's storage | on | building in one base takes what it lacks from your other bases (above) |
| Bring materials for (pieces) | 100 | how many structure pieces the brought materials pay for (placeables: one) |
| Craft with every base's storage | on | crafting counts all your bases; an order brings what this base lacks (above) |
| Refill generators | on | generators, wind turbines, windtraps and Portal Consoles kept full from the base's storage (above) |
| Best quality first | on | windtraps get the better filter first; off: the lower one first |
| Refill cooling systems | on | Industrial Cooling Systems kept full of Processed Ice from the base's storage |
| Refill deathstills | on | an idle deathstill gets a corpse from the base's storage, wherever you are |
| Recycle scrap | on | the base's scrap goes into a Trash Bin, recycled when you are next to the Recycler |
| Quick Deposit on the Terminal and Dump | on | Quick Deposit (F) there takes everything the network holds (above) |
| Blacklist and Trash chests | on | chests named Blacklist, Trash or Trashlist list items to keep in place or to throw away (above) |
| Favorite key | Y | the key that marks the item under the mouse as a favorite (applies after the game restarts) |

## Removing it

Remove it in the launcher. A world loaded without it (or without WiseCore) still loads: placed sorters and bins come
back as Small Storage Containers, their base (the game's own recovery), with what was in them.

## How it works (for modders)

- The native helper: this mod has no DLL of its own. WiseCore's DLL (`WiseCore/native/bridge.hpp`; the mod requires
  WiseCore) gives this mod's Lua guarded memory reads and writes, and engine calls with hand-built parameters. The game
  keeps an inventory's items in native data with no reflected fields. The Lua side is WiseCore's `Scripts/shared/native.lua`
  (`shared/native.lua` in the repository, found with `NativeSharedFolder()`; this mod ships no copy of it, nor of the settings
  upgrade or the Mod Settings link). The helper was written here, until 2026-12-12.
- `Scripts/game.lua`: finds the base's storages (by totem), reads items (the slot array in memory, the item's static
  data through the game's own accessor, re-read only when an inventory's checksum changes), and moves stacks with
  the game's server-side move (the `InventoryMoveItem` console command's body) and, for merges and splits, its join
  and split actions inside the trading inventory. Item ids last one world (the game hands them out again, counting
  from the same number, at every load), so `main.lua` stops while a world loads and `game.forgetWorld` drops what
  was learned about items when it has loaded (UE4SS's `RegisterLoadMapPreHook` / `RegisterLoadMapPostHook`).
- `Scripts/vehicles.lua`: the parked-vehicle rules, pure Lua (`tests/vehicles_test.lua`): a vehicle is armed by a
  trip (someone sat in it, or it moved more than 10 m from where it was last settled: a Cargo Container is carried;
  one seen for the first time is settled, unless someone sits in it or it is carried)
  and unloaded when it stands in a base's area, nobody in it, not hanging from a carrier, still for 3 looks (a look a
  second). Vehicles are known by their entity id, which they keep when the game unloads and remakes them. `game.lua`
  finds them (pawns whose `m_VehicleInventoryComponent` is a valid component; `GetSeatedCharacters`,
  `GetAttachParentActor`), the base's area (the totem's `BoxComponent`s, one per plot: 53.8 m squares on the user's
  base, twice `GetLandClaimRadius`), and gives the cargo (`m_VehicleInventoryComponent.m_Inventory`) to the round as an
  output. Ammo is in `m_AmmoInventories`, never read.
- `Scripts/bin.lua`: the Trash Bin's rules, pure Lua. `main.lua` looks at the bins every 100 ms, by the paths a
  search every second found (a hash lookup each). A piece's `m_PlayersInteracting` (players using it) says whether its
  window is open; when it closes, what the bin holds is approved. With the player within 6 m of a Recycler of the bin's base, each approved stack goes into the backpack
  and `game.recycle` sends the Recycler window's own request (`PlaceableActionRecycleItem`: the Recycler, the item's
  database id, the quantity). The game recycles only from the backpack and only for a player a few metres from the
  Recycler (7.1 m worked, 12 m didn't, whatever the interaction distances), and it doesn't answer: a stack gone from the backpack
  was recycled. Once one is seen gone right after its request, a stack still there right after was refused (until
  then a request gets 1.5 s), and the next stack goes in the same tick. A refused stack goes back into the bin. `WiseCore/pieces.lua`
  has both pieces: the bin is the Small Storage Container with the Ecolab canister, its size from its placeable row
  (`m_InventoryMaxItemCount`, `m_InventoryMaxItemVolume`). Sorters and bins are `BP_SpiceSiloContainer_C` actors whose
  building type is `WC_StorageSorter` / `WC_TrashBin` (`Scripts/game.lua`: `G.sorters`, `G.bins`, `G.isSorter`).
- `Scripts/feed.lua`: generators, deathstills and scrap, pure Lua (`tests/feed_test.lua`): what each machine burns
  (by its row: `WindTurbineOmnidirectional_Placeable`, `WindTurbineDirectional_Placeable`, `Windtrap_Placeable`,
  `LargeWindtrap_Placeable`, `Generator_Placeable`, `SpiceGenerator_Placeable`, `IsotopeGenerator_Placeable`, and the Portals mod's `WC_PortalConsole`, which takes Spice Residue;
  `SuperCooler_Placeable` under its own setting: `feed.rows`), how much fits (the game's room check,
  in doubles on the float sizes), from which stacks, and the bin for scrap. A machine's fuel is in its
  `m_ContainerInventoryComponent` (a `FuelPoweredPlaceable`: 5 slots; 100 volume on a Directional Wind Turbine, 25 on
  a Large Windtrap, live 2026-12-06), filled by the sorter's own moves; the machine's own `OnNonCircuitGeneratorItemAdded`
  fires for them as for a player's deposit. Deathstills (`DeathstillPlaceable`) have no inventory: `m_bIsCorpseDeposited`
  says whether one holds a corpse, and `PlaceableActionDepositCorpse` (the deathstill, the player; no fields of its own)
  takes the corpse from the backpack, only with the player near: refused silently from 33-50 m, taken from 3 m. So
  `game.withPlayerNear` teleports the character 2 m from the deathstill for the request and back in the same frame
  (taken from 79 m, live 2026-12-06; skipped in a vehicle, whose pawn is the vehicle). Scrap counts as approved in a bin (`bin.lua`,
  `state.always`).
- `Scripts/plan.lua`: where items go, pure Lua. Its categories come from the game's `ItemCategoryData` assets
  (`/Game/Dune/GUI/Data/ItemCategories`: a display name and a gameplay tag query each).
- `Scripts/prompt.lua`: the sorter's "Choose look" (E) and "Storage report" (hold E) lines, on
  borrowed native interactions (as the Elevator's and the Model Viewer's prompts), then the game's Manage; its name,
  look and status are the title. Both open WiseCore's shared `window.lua`: the looks with `looks.groups`, the report with `plan.report`.
- `Scripts/looks.lua`: its looks and their groups in the window (tested by `tests/looks_test.lua`); their pictures are in `Icons/Looks`,
  photographed from the game's models with `tools/look_pictures.py`; `Scripts/characters.lua`: the characters (picked
  with the Model Viewer, copied here: this mod needs nothing from it); `game.lua` spawns the character.
- `Scripts/supply.lua`: building with every base's storage, pure Lua (`tests/supply_test.lua`): the cost (the build
  table's times the world's `BuildingCostMultiplier`, rounded up; 0 is free: an empty cost, nothing to bring), what to
  bring, from which stacks, into which storage.
  `main.lua` runs it every 250 ms. `game.lua` reads the game's side (live 2026-12-03): the piece picked
  (`BuildingSystemBrushHandler.m_BuildableBrush.m_BuildableType`, `m_BuildingMode` 0 structures / 1 placeables), the base
  the game builds from (the build component's `m_ConnectedTotem`) and what it counts (its
  `BuildingSystemAvailableResourcesHandler.m_SubscribedResourcesInventories`: backpack, hotbar, equipment, the console's
  inventory, the base's chests), the cost (`CDT_BuildingData` / `CDT_PlaceableData` row, its group's tier in
  `CDT_BuildableGroupData`, times `Default__UserServerCustomSettings.BuildingCostMultiplier`), and the other bases
  (`DunePlaceableTotem`s the player may use: `BaseManagementPermissionUtils:IsActorAllowedToAccessLandclaimImmediate`).
  Every base's storage reads from anywhere in the world (2.7 km apart, live). `game.bring` moves a stack: into the
  trading inventory, a part split off there, onto the target's stack (joined there) or into a free slot, the rest back;
  `game.rescue` puts back whatever a refused step leaves there. It needs the trading inventory (never the backpack:
  putting things back would empty it).
- Crafting (`supply.lua`: `craftTick`, `watchTick`, `craftBefore`/`craftNow`, `order`, `loanDestinations`,
  `afterMerge`; `game.craftWindow`, `game.recipe`, `game.recipeByTitle`, `game.stationIngredients`; `Scripts/craftcache.lua`,
  tested by `tests/craftcache_test.lua`): the window's counts live in a native map in the player's
  `AvailableCraftingResourcesPlayerCacheSubsystem` (+128, a `TSet` of `FName` -> `int32`); the mod writes there what
  all bases hold for every ingredient of the station's recipes (existing entries in place; new ones in a free slot or
  at the end, the elements grown with the game's own allocator, the native bridge's `NativeRealloc`; the set relinked
  into one bucket, which the game rehashes itself), makes the window re-read them
  (`CraftingPanel:UpdateRequiredResourcesSection`), and checks them every frame (`craftcache.check`: byte comparisons)
  against the game's own late updates. A table that fails the layout checks is left alone and said in the log once
  each time a window opens (`craftcache.describe`: the header, the free slots by the bits against the free list as
  linked, the entries, and `craftcache.stats`, what this session's writes did). Orders by keys call none of the window's functions, so the materials are lent
  ahead (`lendFor`), recorded in `craftloans.txt` first, with the base's own part of a merged stack.
- `Scripts/terminal.lua`: the Storage Terminal's rules, pure Lua (`tests/terminal_test.lua`): gathering in name order
  (each stack recorded first), sending home, the records file. `game.terminals`, `game.everyStorage`,
  `game.inventoryKey` (an inventory's entity id: it lasts across loads), `game.itemDb` (an item's database id: the same).
- `Scripts/deposit.lua`: Quick Deposit on the Terminal and the Dump, pure Lua (`tests/deposit_test.lua`): what a tap is
  for, and the request served a few moves a tick. `plan.heldTemplates` (what the network holds) and `plan.deposit` (the
  backpack as an output the planner sweeps alone) have the rules; `prompt.installQuickDeposit` hooks
  `Interaction:OnCompleteInteraction` for the game's Quick Deposit interaction (`BP_StoragePlaceableQuickDepositInteraction_C`
  on every storage, the Terminal's base too), and `game.depositFacts`, `game.mayUseBase`, `game.backpackSource` are the
  game side. The game's own `PlaceableActionStorageQuickDeposit` (one field, `m_Placeable`) cannot be fired at a distant
  storage: it moved nothing at 22 m, and everything at 3.3 m (live 2026-12-10), so the stacks move as the sorter's do.
- `Scripts/favorites.lua` (pure, `tests/favorites_test.lua`): the favorites, by the item's database id and template (the
  database id is in the static data at +112 and survives a restart, 13 of 13 items, live 2026-12-10; entity ids do not).
  `Scripts/favoriteui.lua` (`tests/favoriteui_test.lua`): the tooltip's Favorite line and its key: the item under the mouse
  comes from `InfoCardInputHandlerInventoryBase:OnHighlightedGameItemChanged`, the line is added to the footer
  (`m_FooterList`) after `InfoCardWidget:UpdateActionWidgets`, and the key is a UE4SS key bind.
  `Scripts/favoritehide.lua` (`tests/favoritehide_test.lua`): a loop that takes the favorites off the open Recycler window's
  and vendor window's lists (`m_ListView:RemoveItem` on the entries' `RepairStationListEntryData` and `ShopItemGuiData`) and
  moves the selection off a removed entry. `Scripts/park.lua` and `Scripts/parkrun.lua`
  (`tests/park_test.lua`, `tests/parkrun_test.lua`): the game's own Quick Deposit takes the backpack's items about two ticks
  after `Interaction:OnCompleteInteraction`, so the favorites are set aside in the bank (`PlayerBankInventory`, 500 slots; the
  trading inventory had ten) in that hook's pre-hook and returned by a 50 ms loop once the backpack has changed and stayed
  still, with a journal (`parked.txt`) for a crash. The same engine (`parkrun.markers`, journal `parkedlists.txt`) sets the list
  chests' items aside while the game pays from their base: the bank is not among the inventories it pays building from
  (`m_SubscribedResourcesInventories`, 92 on the user's world) or crafting from, live 2026-12-13.
- `Scripts/lists.lua` (pure, `tests/lists_test.lua`): what a chest's name makes it, the joined lists, which stacks they keep
  in place (`plan.plan` skips a stack marked `list`, `feed.scrapMoves` sends the trash set to the bin), and `deposit.lua` routes
  Quick Deposit by them. `game.storages` leaves the list chests out unless asked, so nothing else treats them as storage;
  `game.listChests` reads them.
- Tests: `lua5.4 StorageSorter/tests/plan_test.lua`, `game_test.lua` (the merge and split steps and their rollbacks,
  and bringing a stack from another base with every step refused in turn), `supply_test.lua` (what to bring for
  building and crafting, from where, to where), `terminal_test.lua`, `deposit_test.lua` (Quick Deposit),
  `bin_test.lua` (the Trash Bin's rules), `feed_test.lua` (generators, deathstills, scrap).
- `research/`: the DevBridge probes used to find all this; MODDING-NOTES, "Inventories and items", has the findings.
- The settings upgrade (WiseCore's `Scripts/shared/settings_upgrade.lua`, tested by `tools/settings_upgrade_test.lua`): rebuilds `mod.ini`
  from `mod.ini.default` with the user's values, at start. The native helper's Lua side has its test in `tools/native_test.lua` (the call guard).
- Build: `tools/package.sh StorageSorter` (tests, then the mod zip in ~/Downloads/Mods/Dune).
