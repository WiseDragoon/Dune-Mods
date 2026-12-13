-- Storage Sorter: things set aside in the player's bank for a while, and the rules of when they come back. Two uses.
-- Favorites: the player's favorite items kept out of the game's own Quick Deposit (F on a chest). The game's deposit cannot be told to
-- leave an item alone, so the favorites in the BACKPACK (the only inventory it reads; the hotbar and the worn gear are never touched, so never
-- parked) are set aside for the moment it takes, and put back in their slots. Measured live on 2026-12-10: the
-- deposit happens about two ticks (some 30 ms) AFTER the tap's interaction completes, and no ServerPerformAction is seen, so the favorites
-- are parked when the tap completes (before the game's code) and returned once the backpack has changed and stayed still, or after a time
-- with no change at all (a tap that found nothing to take). (They were set aside in the trading inventory before: ten places, so the
-- user's fifteen favorites did not fit, 2026-12-13.)
-- Markers: the items of the Blacklist and Trash chests (Scripts/lists.lua), kept out of the game's crafting and building, which pay
-- from the base's chests (the bank is not among the inventories they read, live 2026-12-13). They are away while a crafting window
-- or a picked piece makes their base the one the game pays from, and come back a few ticks after it stops.
-- Pure rules; the moves are made by Scripts/parkrun.lua. What is parked is recorded in a journal (by database id: entity ids are handed out
-- again at every load), so a crash while items are parked does not leave them there: the next start returns them.
local P = {}

P.SETTLE = 2   -- loop ticks the backpack must stay as it is after it changed
P.TIMEOUT = 14 -- loop ticks after the tap, with no change at all, after which the favorites come back anyway
P.GIVE_UP = 20 -- loop ticks of trying to return an item, after which it stays where it is and the player is told
P.IDLE = 5     -- loop ticks nothing needs a marker, after which it goes back

function P.new() return { open = nil } end

function P.isOpen(st) return st.open ~= nil end

-- Which of the items to park: `items` ({ id, slot, template, count }), `isFavorite(item)` (whether it is to be parked), `room` (free
-- places in the bank). Returns the list to park, and how many there is no room for.
function P.pick(items, isFavorite, room)
    local out, left = {}, 0
    for _, it in ipairs(items) do
        if isFavorite(it) then
            if #out < room then out[#out + 1] = it else left = left + 1 end
        end
    end
    return out, left
end

-- A text that says what the backpack holds, to tell whether it changed.
function P.signature(items)
    local parts = {}
    for _, it in ipairs(items) do parts[#parts + 1] = it.id .. ':' .. it.count end
    table.sort(parts)
    return table.concat(parts, ',')
end

-- Starts a park: `parked` are what was set aside ({ id, key, template, slot, from, list, base }: `from` the key of the chest and
-- `list` the kind of list of a marker, `base` its base), `sig` the backpack's signature without them (favorites). While one is open
-- more can be added (markers).
function P.open(st, parked, sig)
    local o = st.open
    if o then
        for _, p in ipairs(parked) do o.parked[#o.parked + 1] = p end
        return
    end
    st.open = { parked = parked, sig = sig, ticks = 0, changed = nil, still = 0 }
end

-- One loop tick with the backpack's present signature. Returns true when the favorites should be returned now.
function P.step(st, sig)
    local o = st.open
    if not o then return false end
    o.ticks = o.ticks + 1
    if sig ~= o.sig then
        o.sig, o.changed, o.still = sig, true, 0
    elseif o.changed then
        o.still = o.still + 1
    end
    if o.changed then return o.still >= P.SETTLE end
    return o.ticks >= P.TIMEOUT
end

-- Markers: the ones due back. `needed(record)` says whether the game could still pay from the record's base; one not needed for
-- P.IDLE ticks in a row is due.
function P.due(st, needed)
    local due = {}
    for _, p in ipairs(st.open and st.open.parked or {}) do
        if needed(p) then
            p.idle = 0
        else
            p.idle = (p.idle or 0) + 1
            if p.idle >= P.IDLE then due[#due + 1] = p end
        end
    end
    return due
end

-- A return went through for `done` (the set of the ones that are back, by id): drops them from the record. `tried` are the ones the return
-- was tried for (all that are parked when not given): one that is not back counts a try, and after P.GIVE_UP tries it is given up
-- (no longer kept track of, returned in `gaveUp`; it stays in the journal). Returns what is still parked; the park is over when
-- that is empty.
function P.returned(st, done, tried)
    local o = st.open
    local tries = {}
    for _, p in ipairs(tried or o.parked) do tries[p.id] = true end
    local left, gaveUp = {}, nil
    for _, p in ipairs(o.parked) do
        if not done[p.id] then
            if tries[p.id] then p.tries = (p.tries or 0) + 1 end
            if (p.tries or 0) >= P.GIVE_UP then
                gaveUp = gaveUp or {}
                gaveUp[#gaveUp + 1] = p
            else
                left[#left + 1] = p
            end
        end
    end
    o.parked = left
    if #left == 0 then st.open = nil end
    return left, gaveUp
end

-- ---- the journal: one line per parked item, "databaseId template slot", and for a marker "... chestKey list" -------------------------------
P.FAVORITES_HEADER = '; items set aside while the game\'s Quick Deposit runs (Storage Sorter favorites): database id, template, backpack slot'
P.MARKERS_HEADER = '; items of the Blacklist and Trash chests set aside while you craft or build (Storage Sorter): database id, template, slot, chest, list'

function P.serialize(parked, header)
    if #parked == 0 then return '' end
    local lines = { header or P.FAVORITES_HEADER }
    for _, p in ipairs(parked) do
        local line = string.format('%s %s %d', p.key, p.template, p.slot)
        if p.from then line = line .. string.format(' %s %s', p.from, p.list or '-') end
        lines[#lines + 1] = line
    end
    return table.concat(lines, '\n') .. '\n'
end

function P.parse(text)
    local out = {}
    for line in (text or ''):gmatch('[^\r\n]+') do
        local key, template, slot, from, list = line:match('^%s*(%d+)%s+(%S+)%s+(%d+)%s*(%S*)%s*(%S*)%s*$')
        if key then
            out[#out + 1] = { key = key, template = template, slot = tonumber(slot), from = (from ~= '' and from ~= '-') and from or nil,
                list = (list ~= '' and list ~= '-') and list or nil }
        end
    end
    return out
end

return P
