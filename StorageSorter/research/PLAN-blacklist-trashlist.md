# Storage Sorter: Blacklist and Trash chests (plan, 2026-12-13)

Nothing is built yet. The request (user, 2026-12-13), in short:

- A chest named **Blacklist**: every item kind inside it is never moved out of any other chest, the Dump included.
- A chest named **Trash** or **Trashlist**: every item kind inside it is sent to the Trash Bin from everywhere else.
- Several chests of one kind are joined. Their items still count for Quick Deposit (F on the Terminal or a Dump), and a deposited stack is treated by its list: trash goes to the bin; a blacklisted stack goes where the item already is, else (on a Dump) stays in that Dump, (on a Terminal) goes where the sorter would put it.

## What the code does today (all read, nothing probed live)

- A chest named "Trash" or "Blacklist" is a free label (`plan.isLabel`): the sorter leaves it alone. Nothing to undo.
- `plan.plan`: sweeps outputs and Dumps first (`sweep`), then storages holding misplaced items, then merges stacks of one item in one storage. A Dump is a `kind = 'storage'` that never receives.
- Scrap already goes to a Trash Bin: `main.feedBase` picks the closed bin nearest a Recycler (`feed.scrapBin`), `feed.scrapMoves` moves what fits, `binState.always` (the scrap set) makes the bin loop recycle it without the bin being closed on it. The Trash list is the same path with another set of templates.
- Quick Deposit: `deposit.step` plans the backpack (a synthetic output) with `plan.deposit`; "the network holds it" is `plan.heldTemplates` (storages that receive; Dumps and outputs do not count).
- **The Storage Terminal gathers every stack of every storage of every base into itself while its window is open** (`terminal.lua`, via `game.everyStorage`), and sort rounds are not paused meanwhile. Building/crafting supply also takes from other bases' chests. So a list chest must be kept out of those paths, or the list reads empty for a while and the Blacklist lets go.
- Items are matched by template (Healkit and Healkit Mk2 are two entries, as in the request), never by the chest-name trimming.

## Design

**New `Scripts/lists.lua` (pure, lua5.4-tested): the one place that knows what a list chest is**
- `kind(name)`: the words of the name are exactly `blacklist`, `trash` or `trashlist` (any case) -> 'blacklist' / 'trash' (the style of `plan.isDump`).
- `rules(chests)`: joins the chests' item templates into `{ black = {template=true}, trash = {template=true} }`. A template in both: the Blacklist wins (nothing is destroyed), logged once.
- No list chests -> empty rules -> behaviour and every existing test unchanged.

**Keeping list chests out of every other path (`game.lua`, `main.lua`)**
- `G.storages` marks each chest `s.list = lists.kind(name)` (only while the setting is on).
- `readStorages` (the one reader for rounds, Quick Deposit and the report) leaves marked chests out: the planner, the refills, the deathstills and the deposit never see them, so a stack in a list chest is never moved and never counted as a holder or a destination.
- `G.everyStorage` (the Terminal's gathering) and the supply's source choice skip marked chests (a test each).
- New `G.listRules(pawn)`: reads the marked chests of every base the player may use (names first, items only for the few that match) and returns the joined rules. `pass()` computes it once per round and logs when it changes ("blacklist: 3 items, trash: 2 items").

**`plan.lua`**
- `lists.mark(list, rules)` sets `it.pinned` on stacks that must stay: trash-listed ones anywhere (they are the bin's, never sorted into a chest meanwhile), blacklisted ones in chests and Dumps (`kind == 'storage'`), not in machine outputs.
- `sweep` **and the merge pass** skip pinned stacks (they still count for room).
- `plan.plan`'s trailing `only` becomes an options table (`only`, and for deposits `holders`, `dumpId`).
- `heldTemplates` adds the lists' templates (they count for Quick Deposit).

**Trash path (`feed.lua`, `main.lua`)**
- `scrapMoves` takes the wanted set instead of the fixed `F.SCRAP`: scrap (when "Recycle scrap" is on) plus `rules.trash`; it never takes a blacklisted stack out of a chest.
- `feedBase` also runs when the rules have a Trash list; the choice of bin (closed, nearest a Recycler) moves into a helper that Quick Deposit shares.
- `binState.always` = scrap set + trash set.
- No bin in the base, or it is full: the stacks stay where they are (pinned) and one log line per base says so. A full bin limits itself: `scrapMoves` checks room.

**`deposit.lua`**, per backpack stack, favorites still untouched (the lists come from `g.listRules`; list chests are already out of `others`, so a Blacklist chest is never the "holder"):
1. trash-listed -> the base's bin; none or full: the stack stays in the backpack and the "stayed" message says why;
2. blacklisted -> the chest/Dump of the base that holds the item (most held, with room); no holder: on a Dump, into the tapped Dump; on a Terminal, the sorter's normal rules; holders all full: stays in the backpack;
3. everything else as today.
`G.depositFacts` also returns the tapped chest's inventory id (the Dump case).

**Parking the markers while the game pays for something (the user's choice, 2026-12-13)**
Why: the game's own crafting and building take from the chests of the base they happen in, and the server does the charging, so a marker can be used up and its entry would drop out unseen. The user wants the chest to stay the one place that shows and edits the whole list, with no saved copy and no guessing, so a marker that the game could use is out of its chest while the game can pay from it.
- **Which markers.** Only the ones the game could use: markers whose item is an ingredient of the open station's recipes (`G.stationIngredients()`, which `viewOf` already reads for the window's counts) or of the picked build piece's cost (`G.piece(row).base`). A Healkit marker is never parked for a fabricator that crafts no Healkit. This keeps the number parked small (usually none, a few at most), the moves few, and the list chests full the rest of the time.
- **When.** (a) A crafting window is open (`G.craftWindow()`: the station's base is `w.totem`), also in the pre-hooks of the Craft buttons that `supply.order` already uses, before the game takes anything. (b) A build piece is picked on a base's land (`G.buildTarget()`: the base is `t.totem`; its `inventories` is the game's own subscribed list), re-checked when the piece changes. Only the list chests of that one base: the game pays from no other. Parking depends only on `ChestLists`, not on the "build/craft from every base" settings.
- **Where: the player's bank** (`PlayerBankInventory.PlayerBankInventory_Inner`, 500 slots, volume limit 30000; the user's choice 2026-12-13). The trading inventory is out: it has 10 slots (the user met it: 15 favorites, "5 could not be parked"), the building supply and the crafting loans need 3 of them free for their splits, and `G.bring` first calls `G.rescue`, which moves every stack in it into the base's storage. The bank has none of that: nothing else of the mod reads or sweeps it, so no reserved-stack change in `rescue`/`leftovers` is needed. It is the game's own storage for the player, shown in the bank window, so a marker that could not come back is visible and takable there. Whole-stack moves only (`game.move`: no splits, no player actions); the target is the inventory found by `owned`-style lookup through the pawn's name, never a hand-made entity id, and every move's destination is verified afterwards (2026-12-08: a wrong entity id was accepted silently and put a cell in the user's bank). Room: the bank's free slots now, and the game refuses a move that breaks the volume limit (the marker then stays exposed and one message says so). The mod touches only what it parked itself, found by database id from its own journal, and reads nothing else in the bank.
- **Back.** To the same chest and slot, once the release rule says so (below); slot taken: another free slot of the chest; chest full: another list chest of the same kind in that base; nowhere: stays parked, retried, and after the same give-up as favorites the player is told. Release rule: no crafting window of that base is open and no build piece has been picked for a few ticks (no flicker). There is no wait for the station to go idle: the game takes the whole order's materials when the order is placed (measured 2026-12-13, below), so a craft already queued takes nothing more from the chests.
- **Measured (live check, 2026-12-13): the materials are taken when the order is placed.** Two Cutteray Mk6 ordered with Craft Amount while timed crafting was on and the window closed 3 s later: every ingredient of both crafts left the chests in one step (8 Thermoelectric Coolers, 6 Ray Amplifiers, 38 Plastanium, 24 EMF, 22 Spice, 22 Cobalt Paste) and nothing more for the next 30 s while the crafts ran. The user knows it the same way from play. So the markers come back as soon as the window closes, and the README sentence is simply "while you craft or build".
- **Journal.** Written before the move, one line per marker: database id, template, list kind (blacklist/trash), origin chest (`G.inventoryKey`), slot. At start a leftover journal is recovered from the bank by database id, as `parkrun.recover` does for favorites today (it also looks in the trading inventory once, for a journal the old version left there).
- **One mechanism, two instances, no copy.** `park.lua` / `parkrun.lua` stay one module (records, journal, room, give-up, recovery) and are created twice, each with its own state and its own journal file: favorites (source: the backpack; release: the backpack settles) and markers (source: the list chests of the base in use; release: the rule above). Both instances park in the bank (the user's order, 2026-12-13: with more than 10 favorites the trading inventory's 10 slots fail): the place is a parameter of the module, set to the bank for both, which also moves the favorites' parking around the game's Quick Deposit. Today's journal is untouched, so no compatibility code. Favorites' `before()` checks only its own state, so a Quick Deposit (F) while markers are away still protects the favorites. The leftovers sweep guard (`parkBusy()` in `sortBase`) goes away with the move, since nothing is parked in the trading inventory any more; the "your trading inventory is full" favorites message becomes "your bank is full".
- **The lists keep working while parked.** The chests look empty meanwhile, so `lists.rules` adds the journal's markers, each by the kind written in its line, to those read in the chests. The rules never flicker, and a marker that cannot come back, or whose chest was renamed or destroyed meanwhile, still counts.
- **Seen by the user.** While a parked item is away, the list chest they open lacks it, and it can be seen in the bank window. How long is the open measurement above.
- **Coverage.** Crafting windows and building are the game's payment paths from base storage that the code knows (the Recycler and the repair list read only the backpack and the machine). A path not seen would still use a marker and the entry would drop: the benign direction, and nothing worse than before.

**Setting** `ChestLists` ("Blacklist and Trash chests", default on, live): the kill switch for the destructive half and for the parking. Needs `settings_upgrade.lua` + `mod.ini.default` + its test.

**Docs**: README section; mod.ini text in full sentences with a numbered example; Nexus page text (main checkout's mod-pages/StorageSorter.txt). No version bump until the user says.

## Tests (offline)
`lists_test` (names, joining several chests, conflict); `plan_test` (a blacklisted stack stays in a Dump and in a misplacing chest, is not merged, outputs are still emptied, trash is never sorted, pinned stacks still fill room); `feed_test` (wanted set, blacklist skipped, no bin); `deposit_test` (held includes the lists; trash with and without bin; blacklist to a holder incl. a Dump; no holder: Dump vs Terminal; holders full); `terminal_test` and `supply_test` (list chests are not gathered or taken from); `park_test` and `parkrun_test` (two instances with their own state and journal, favorites' `before()` still parks while markers are away, only ingredient markers are parked, room is the bank's free slots and a refused move leaves the marker exposed with one message, return to the same slot or another, release as soon as no window of the base is open and no piece is picked, recovery from the journal with the list kind); a test that the markers' place is the bank and never the trading inventory; `lists_test` also covers the journal's templates counting while parked; settings_upgrade test. Then the whole suite.

## Decisions taken (the user can change them)
1. **Scope: joined across every base the player may use**, applied in every base with a sorter (the user's "storage network" and "joined"). A Terminal deposit puts into its own base as today.
2. Accepted names: exactly Blacklist, Trash, Trashlist (any case); "Trash list" with a space is not.
3. Machine outputs (refineries, Recycler, vehicle cargo) are emptied whatever the lists say: the request names chests. With the Blacklist, only moves *out of chests* stop.
4. Trashing reaches every chest, specialized ones too (Healkits in a Medical Bin go if Healkit is on the Trash list): "found in the storage network".
5. The game's crafting and building cannot use up a marker, because the markers are parked while they run (see "Parking the markers" above). F on a list chest still deposits into it as for any chest.

## Answered by the user (2026-12-13)
- **Blacklist reach: the sorter's own moves only** (rounds, scrap, Quick Deposit). Refills, service and supply keep their own settings ("we have settings for that").
- **Healkit is recyclable** (user knows). In general a non-recyclable item put on the Trash list piles up in the bin until the user notices: accepted as the user's mistake, optionally surfaced (see Open).

## Open
- **RESOLVED: vanilla consumes markers.** The game's crafting and building pay from base storage and the server charges them, so the mod cannot stop it. The user went through the options: a tooltip key with a saved list (A) cannot show the whole list or remove an entry once no item of the kind exists; a chest in a base where nothing is crafted (F) is out; a saved list remembered by the mod (C) leaves a used-up entry that nobody can see or remove, and the player's distance to the chest cannot tell a used-up marker from one taken out (the chest can stand next to a fabricator); the same goes for a top-up that guesses from the open window. **Chosen: parking the markers while the game pays** (Design, above): safer than guessing, and the chest stays the only record.
- Optional: a one-line log or message when the bin holds stacks the Recycler refused after a recycle round (the user's "accumulate until they notice").

## Live checks done 2026-12-13 (DevBridge, the user at the game)
- The bank: `PlayerBankInventory.PlayerBankInventory_Inner`, 500 slots, volume limit 30000, 17 stacks in use (read only). Found by the pawn's name as `probe_park_slots.lua` does.
- Moving one backpack stack into the bank and back with `game.move` worked: it landed in bank slot 17 and came back to its own backpack slot with the same count. A print error in my first probe stopped it after the first move, so the stack sat in the bank for about a minute until a second call put it back (verified slot and count). Lesson for the build: never `tostring()` a value that can be "no value", and write the journal before the move.
- **Build payment list does not contain the bank** (read live with a piece picked, 92 inventories: backpack, hotbar, equipment, every chest of the base, and the machines' `OutcomeInventory` outputs; no bank, no trading inventory).
- **Crafting does not read the bank** (Cutteray Mk6 at a fabricator: the base's only 379 Thermoelectric Coolers, which no other base had either, were moved into the bank; the Craft button stayed active but pressing it, and its Space key, did nothing; nothing else was consumed; the coolers went back to their own chest and slot, 379). Not yet seen: the same craft working with the coolers back (control).
- **Queued craft:** the whole order is taken when it is placed (see Measured above); no later consumption.
- Not yet checked: timing (the markers are away before the first Craft click).

## Risks
- A chest already named Trash/Blacklist/Trashlist becomes a list when this ships (the kill switch covers it).
- Recycling needs the player near a Recycler; trash waits in the bin until then, as scrap does.
- The list half (names, rules, planner, deposit, bin) makes no new game call: only chest names, items and the bin path already in use, so it needs no probe.
- **Parking needs a live check first** (hands off while the user plays; DevBridge only after they say so): (1) the bank is found by name through the pawn (`research/probe_park_slots.lua` already does), read its free slots and volume (read only), and that neither a crafting window nor the build list reads it (the build list is readable: `m_SubscribedResourcesInventories`; for crafting the end-to-end test is the proof); moving a stack into the bank and back with `InventoryMoveItem` already worked live on 2026-12-08 (chest to backpack to bank and back); whether it also works with no banker near is part of this check; (2) end to end: a Trash chest whose only copy of an item a recipe needs is the marker; with the window open the Craft must be refused, and after closing the marker is back in its slot; the same for a build piece; (3) timing: the markers are away before the first Craft click, measured from the window opening and from picking the piece; (4) a game closed while markers are parked: the next start returns them from the journal; (5) a build with the supply on while a marker is parked: the marker stays in the bank, and a Quick Deposit (F) with more than 10 favorites in the backpack parks all of them in the bank (the case that fails today).
- A crash or a reload while parked leaves the markers in the bank until the next start returns them from the journal; meanwhile they are visible in the bank window.
- The bank is the user's own savings box: the mod must never move or read anything there except the markers in its own journal (see the Where bullet).
- A marker that is an ingredient is away only while the user has a crafting window open or a build piece picked in that base; the README says so.
