-- Storage Sorter: keeps the player's favorite items out of the game's own Quick Deposit (F on a chest). The game's deposit cannot be told to
-- leave an item alone, so the favorites in the BACKPACK (the only inventory it reads; the hotbar and the worn gear are never touched, so never
-- parked) are set aside in the trading inventory for the moment it takes, and put back in their slots. Measured live on 2026-12-10: the
-- deposit happens about two ticks (some 30 ms) AFTER the tap's interaction completes, and no ServerPerformAction is seen, so the favorites
-- are parked when the tap completes (before the game's code) and returned once the backpack has changed and stayed still, or after a time
-- with no change at all (a tap that found nothing to take).
-- Pure rules; the moves are made by main.lua. What is parked is recorded in a journal (by database id: entity ids are handed out again at
-- every load), so a crash while items are parked does not leave them there: the next start returns them.
local P = {}

P.SETTLE = 2   -- loop ticks the backpack must stay as it is after it changed
P.TIMEOUT = 14 -- loop ticks after the tap, with no change at all, after which the favorites come back anyway
P.GIVE_UP = 20 -- loop ticks of trying to return an item, after which it stays where it is and the player is told

function P.new() return { open = nil } end

function P.isOpen(st) return st.open ~= nil end

-- Which of the backpack's items to park: `items` ({ id, slot, template, count }), `isFavorite(item)`, `room` (free places in the trading
-- inventory). Returns the list to park, and how many favorites there is no room for.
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

-- Starts a park: `parked` are what was set aside ({ id, key, template, slot }), `sig` the backpack's signature without them.
function P.open(st, parked, sig)
    st.open = { parked = parked, sig = sig, ticks = 0, changed = nil, still = 0, tries = 0 }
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

-- A return went through for `done` (the ones that are back): drops them from the record. Returns what is still to return; the park is over
-- when that is empty. After GIVE_UP ticks of trying, the rest is given up (returned in `gaveUp`).
function P.returned(st, done)
    local o = st.open
    local left, gaveUp = {}, nil
    for _, p in ipairs(o.parked) do
        if not done[p.id] then left[#left + 1] = p end
    end
    o.parked = left
    o.tries = o.tries + 1
    if #left == 0 then
        st.open = nil
    elseif o.tries >= P.GIVE_UP then
        gaveUp = left
        st.open = nil
    end
    return left, gaveUp
end

-- ---- the journal: one line per parked item, "databaseId template slot" ----------------------------------------------------------------
function P.serialize(parked)
    if #parked == 0 then return '' end
    local lines = { '; items set aside while the game\'s Quick Deposit runs (Storage Sorter favorites): database id, template, backpack slot' }
    for _, p in ipairs(parked) do lines[#lines + 1] = string.format('%s %s %d', p.key, p.template, p.slot) end
    return table.concat(lines, '\n') .. '\n'
end

function P.parse(text)
    local out = {}
    for line in (text or ''):gmatch('[^\r\n]+') do
        local key, template, slot = line:match('^%s*(%d+)%s+(%S+)%s+(%d+)%s*$')
        if key then out[#out + 1] = { key = key, template = template, slot = tonumber(slot) } end
    end
    return out
end

return P
