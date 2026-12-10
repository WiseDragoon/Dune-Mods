-- Storage Sorter: Quick Deposit on a Storage Terminal or a Dump (the user, 2026-12-09). Rules and steps; the game side is
-- passed in (main.lua), or a fake in tests/deposit_test.lua.
--
-- The game's Quick Deposit (F on a chest) puts the stacks of the player's backpack that match what that chest holds into
-- it. On a Terminal or a Dump it takes every stack whose item the whole network holds, and puts it where the sorter would
-- (plan.deposit). The network is every base the player may use for a Terminal, and the Dump's own base for a Dump, which
-- works only in a base with a sorter, like its sweeping. Only the backpack: the hotbar and what is worn are never touched
-- (the game's own Quick Deposit leaves them alone too: the user). Favorite items (Scripts/favorites.lua) are never taken either.
--
-- The game's deposit action itself can't be used for this: fired at a storage it works only within a few metres (live
-- 2026-12-10: a chest 3.3 m away took the darts, one 22 m away nothing). Our own moves work at any distance, as the
-- sorter's do.
--
-- The tap (Scripts/prompt.lua) only notes the request (D.request); a loop (D.step, every 100 ms) does the moves, D.MOVES a
-- tick, until nothing more moves.
local DIR = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/[^/]+$') or '.'
local plan = dofile(DIR .. '/plan.lua')
local D = {}

D.MOVES = 50 -- moves a tick at most (a move with its check takes well under 1 ms; a merge a few)
D.TICKS = 20 -- ticks a request is served at most

function D.newState() return { job = nil } end

-- What a tap on a piece is for: 'terminal' (a Storage Terminal), 'dump' (a storage named Dump in a base with a sorter), or
-- nil. facts: { row, name (as given in Manage, '' when never renamed), totem (its base) } (game.depositFacts, nil for a
-- build preview). rules: { terminalRow, storageRows (set of the storages' rows), hasSorter(totem) }.
function D.kind(facts, rules)
    if not (facts and facts.row) then return nil end
    if facts.row == rules.terminalRow then return 'terminal' end
    if rules.storageRows[facts.row] and plan.isDump({ name = facts.name }) and rules.hasSorter(facts.totem) then return 'dump' end
    return nil
end

-- Notes a request; false when there is none to note, or one is being served (a second tap does nothing).
function D.request(st, kind, totem)
    if st.job or not kind then return false end
    st.job = { kind = kind, totem = totem, ticks = 0 }
    return true
end

-- One tick of the request being served. g: the game side:
--   player() -> controller, pawn          backpackSource(pawn) -> the backpack as a planner source (an output), or nil
--   isFavorite(pawn, item) -> bool        whether a backpack stack ({ id, template, ... }) is one of the player's favorites
--   mayUseBase(pawn, totem) -> bool       everyStorage(pawn) -> every storage of every base the player may use (planner
--                                         records with base, items), the cached reads as they are
--   storages(totem) -> the base's storages and outputs, as the game finds them
--   read(pawn, stores) -> list, catalog, byId   (the planner's view of them; byId by id)
--   names() -> every item name in the game   refusals(byId) -> the planner's `avoid`
--   run(pc, pawn, moves, catalog, byId) -> moves made, the first refusal's reason
--   showMessage(text) -> sent?
-- log(text) says what happens. Returns nothing.
function D.step(g, st, log)
    local job = st.job
    if not job then return end
    local pc, pawn = g.player()
    local source = pawn and g.backpackSource(pawn)
    if not source then st.job = nil return end
    job.ticks = job.ticks + 1
    if job.ticks == 1 then
        -- what the network holds, noted once as the request comes (what it puts away adds to it)
        if not g.mayUseBase(pawn, job.totem) then st.job = nil return end
        local network = {}
        for _, s in ipairs(g.everyStorage(pawn)) do
            if job.kind == 'terminal' or s.base == job.totem then network[#network + 1] = s end
        end
        job.held = plan.heldTemplates(network)
    end
    local stores = g.storages(job.totem)
    stores[#stores + 1] = source
    local list, catalog, byId = g.read(pawn, stores)
    local bag, others = nil, {}
    for _, s in ipairs(list) do
        if s.id == source.id then bag = s else others[#others + 1] = s end
    end
    if not bag then st.job = nil return end
    -- the favorites stay where they are: not planned, and not counted as stacks that found no room
    local kept = {}
    for _, it in ipairs(bag.items) do
        if not g.isFavorite(pawn, it) then kept[#kept + 1] = it end
    end
    bag.items = kept
    local moves = plan.deposit(others, bag, job.held, catalog, D.MOVES, g.names(), g.refusals(byId))
    if #moves == 0 then
        -- done: the stacks of the network's items still in the backpack have nowhere to go
        st.job = nil
        local left = #bag.items
        if left > 0 then
            local text = string.format('Quick Deposit: %d stack%s stayed in your backpack (no room for %s in this base\'s storage)',
                left, left == 1 and '' or 's', left == 1 and 'it' or 'them')
            log(text)
            if not g.showMessage(text) then log('Quick Deposit: the message could not be shown') end
        end
        return
    end
    local done, why = g.run(pc, pawn, moves, catalog, byId)
    if done == 0 or job.ticks >= D.TICKS then
        st.job = nil
        log('Quick Deposit stopped' .. (why and (': ' .. why) or ''))
    end
end

return D
