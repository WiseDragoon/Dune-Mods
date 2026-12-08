-- Storage Sorter: refuelling a parked vehicle from the base's storage (pure Lua, no game calls: tests/refuel_test.lua). The
-- game's own refuel (DunePlayerController:ServerRefuelVehicle) takes ONE fuel cell per call, the one with the least fuel in the
-- player's BACKPACK (BackpackInventory_Inner only: not the bank, not a sub-inventory), and drains it into the vehicle until the
-- cell is empty (then it is deleted) or the tank is full. So a session is: the player's own cells (their emergency fuel) are
-- PARKED in a storage of the base (a chest keeps them across a crash; a sub-inventory of the backpack may not even exist), then the
-- base's cells are STAGED into the backpack one at a time, the least fuel first, a refuel is sent after each, and in the end what
-- is left of the last cell goes back to its storage and the parked cells go back to their exact slots. Every exit goes through
-- that restore. Live facts (2026-12-08): MODDING-NOTES / the memory notes.
-- The user's rules: never touch the player's bank; never use their own cells; if there is no room to park them, or they cannot
-- be moved, postpone; fuel capacity can change with augments, so the capacity is never assumed, only the game's answer used.
-- A session keeps plain data only (ids, paths, numbers), never a game object: the objects are found again at every step.
local R = {}

R.CELLS = { FuelCanister = true, FuelCanister_Medium = true, FuelCanister_Large = true } -- Small, Medium, Large Vehicle Fuel Cell
R.SETTLE_S = 3    -- a staged cell that has not changed this long after the call, with no signal: nothing was drained
R.GIVE_UP_S = 60  -- a drain that never ends

-- A session over `ops`, all of them in the game thread:
--   ops.own()          the player's own vehicle fuel cells in the backpack: { { id, template, amount, slot } }, or nil if they
--                      cannot all be read (then nothing starts)
--   ops.parkRoom()     how many cells the parking place (a storage of the base) takes, 0 or nil if there is none
--   ops.park(cell)     the cell into the parking place: true if it is there
--   ops.unpark(cell)   the cell back into the backpack, to its slot (else any free one): true if it is there
--   ops.cells()        the base's cells: { { id, template, amount, store } }, any order
--   ops.stage(cell)    a base cell into the backpack: true if it is there
--   ops.unstage(cell)  the cell, if it still exists, back to its storage: true if it is there (or gone)
--   ops.amount(id)     a cell's amount now, nil when it is gone (emptied: the game deletes it)
--   ops.send()         the refuel request, with the player next to the vehicle: true, or false and why
--   ops.signal()       what the game said since the request (and forgets it): nil, { relative = 0..1 } or { full = true }
--   ops.journal(list)  writes the parked cells ({ { template, amount, slot } }) to disk, or deletes the file when nil: true if done
--   ops.now()          seconds
-- Returns the session, or nil and why (postponed: nothing was moved, or all was put back).
function R.begin(ops)
    local cells = ops.cells()
    if #cells == 0 then return nil, 'no fuel cells in the base' end
    local own = ops.own()
    if not own then return nil, 'your backpack could not be read' end -- a cell not seen is a cell the game may use
    if #own > 0 and (ops.parkRoom() or 0) < #own then return nil, 'no room to park your own fuel cells' end
    table.sort(cells, function(a, b)
        if a.amount ~= b.amount then return a.amount < b.amount end
        return a.id < b.id
    end)
    local s = { queue = cells, parked = {}, phase = 'next', result = nil, stuck = 0 }
    if #own > 0 then
        local list = {}
        for _, c in ipairs(own) do list[#list + 1] = { template = c.template, amount = c.amount, slot = c.slot } end
        -- before the first move: a crash must not strand the emergency fuel (and without the record nothing is moved)
        if not ops.journal(list) then return nil, 'the list of your parked fuel cells could not be written' end
        for _, c in ipairs(own) do
            if not ops.park(c) then
                for _, p in ipairs(s.parked) do ops.unpark(p) end
                ops.journal(nil)
                return nil, 'your own fuel cells could not be parked'
            end
            s.parked[#s.parked + 1] = c
        end
    end
    return s
end

-- Ends the session: what is left of the staged cell back to its storage, the parked cells back to their slots. The journal is
-- deleted only when every cell is in place (else it stays, and `stuck` says how many are not).
local function finish(s, ops, result, why)
    s.result, s.why = result, why
    if s.cell then
        if ops.amount(s.cell.id) ~= nil then
            if not ops.unstage(s.cell) then s.stuckCell = s.cell end
        end
        s.cell = nil
    end
    for _, p in ipairs(s.parked) do
        if not ops.unpark(p) then s.stuck = s.stuck + 1 end
    end
    if s.stuck == 0 then ops.journal(nil) end
    s.phase = 'done'
    return 'done'
end

-- One tick (about a second). Returns 'working' or 'done' (s.result: 'full', 'cells' (the cells ran out, the tank is not full),
-- 'nodrain' (nothing was drained and nothing was said: full already, or the request was ignored), 'failed' and s.why).
function R.step(s, ops)
    if s.phase == 'done' then return 'done' end
    local now = ops.now()
    if s.phase == 'next' then
        local c = table.remove(s.queue, 1)
        if not c then return finish(s, ops, 'cells') end
        if not ops.stage(c) then return finish(s, ops, 'failed', 'a fuel cell could not be moved to your backpack') end
        s.cell, s.start = c, ops.amount(c.id) or c.amount
        s.last, s.sentAt, s.changedAt = s.start, now, now
        ops.signal() -- forget what was said before this request
        local ok, why = ops.send()
        if not ok then return finish(s, ops, 'failed', why) end
        s.phase = 'drain'
        return 'working'
    end
    local said = ops.signal()
    if said and (said.full or (said.relative and said.relative >= 0.999)) then return finish(s, ops, 'full') end
    local a = ops.amount(s.cell.id)
    if a == nil then -- the cell is gone: emptied into the tank
        s.cell, s.phase = nil, 'next'
        if said and said.relative and said.relative < 0.999 then s.notFull = true end
        return 'working'
    end
    if a < s.last - 0.01 then
        s.last, s.changedAt = a, now -- still draining
    elseif now - s.changedAt >= R.SETTLE_S then
        if a < s.start - 0.01 then return finish(s, ops, 'full') end -- drained some and stopped: the tank is full
        return finish(s, ops, 'nodrain')
    end
    if now - s.sentAt > R.GIVE_UP_S then return finish(s, ops, 'nodrain') end
    return 'working'
end

-- Ends a session early (the world is changing, the player got in a vehicle): everything back where it was.
function R.abort(s, ops, why)
    if s.phase == 'done' then return end
    finish(s, ops, 'failed', why or 'stopped')
end

-- After a restart with a journal on disk: the parked cells are in storages of the base under new item ids, or already in the
-- backpack (the game's last save came before the parking, or after the restore). entries: the journal's { { template, amount,
-- slot } }; ops.bagCells() and ops.stored() -> { { id, template, amount } } of the backpack's cells and the base's; ops.unpark(cell)
-- as above (cell.slot = the journal's). An entry is satisfied by a cell in the backpack with its template and amount (the cell
-- is in place), else the matching cell of the base's is moved back; no other cell is moved. Returns how many were put back,
-- how many were already in place and how many are still missing (the journal is kept while any is).
local function matching(have, e) -- the closest in amount (a base cell of 799.8 must not stand in for the 800.0 that was parked)
    local at, best = nil, 0.5
    for i, c in ipairs(have) do
        local d = math.abs(c.amount - e.amount)
        if c.template == e.template and d < best then at, best = i, d end
    end
    return at
end

function R.recover(entries, ops)
    local inBag, stored = ops.bagCells(), nil
    local back, inPlace, missing = 0, 0, 0
    for _, e in ipairs(entries) do
        local at = matching(inBag, e)
        if at then
            table.remove(inBag, at)
            inPlace = inPlace + 1
        else
            stored = stored or ops.stored()
            local found = matching(stored, e)
            if found then
                local c = table.remove(stored, found)
                if ops.unpark({ id = c.id, template = c.template, amount = c.amount, slot = e.slot }) then back = back + 1 else missing = missing + 1 end
            else
                missing = missing + 1
            end
        end
    end
    return back, inPlace, missing
end

-- The journal's text and back: one "template amount slot" line per parked cell.
function R.serialize(list)
    local lines = { '; Storage Sorter: your own fuel cells parked for a refuel (template amount slot). Deleted when they are back.' }
    for _, e in ipairs(list) do lines[#lines + 1] = string.format('%s %.3f %d', e.template, e.amount, e.slot) end
    return table.concat(lines, '\n') .. '\n'
end

function R.parse(text)
    local list = {}
    for line in (text or ''):gmatch('[^\r\n]+') do
        local t, a, s = line:match('^%s*([%w_]+)%s+(%-?[%d%.]+)%s+(%-?%d+)%s*$')
        if t then list[#list + 1] = { template = t, amount = tonumber(a), slot = tonumber(s) } end
    end
    return list
end

return R
