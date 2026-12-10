-- Storage Sorter: the moves that keep favorites out of the game's own Quick Deposit (the rules are in Scripts/park.lua, read them first).
-- before() runs when a Quick Deposit tap completes (before the game's code): the backpack's favorites go to the trading inventory.
-- step() runs every 50 ms: it puts them back when the deposit is over, and, after a game that closed while some were away, from the
-- journal. busy() is true while any are away: nothing else may sweep the trading inventory then (the sorter's leftovers sweep would
-- take them for a failed move's stacks and deposit them itself).
--   env.park       Scripts/park.lua (the rules)
--   env.game       Scripts/game.lua (player, backpack, items, context, freeSlots, move, holds, slotFree, showMessage)
--   env.keyOf(pawn, id)       the item's database id as text and its template, or nil
--   env.isFavorite(key, template)
--   env.read(path), env.save(path, text)     the journal's file (saving '' removes it)
--   env.log(text)
local R = {}
R.RECOVER_TRIES = 30 -- seconds the journal is looked for in the trading inventory (the world's inventories may fill in late)

function R.new(env)
    local g, park = env.game, env.park
    local self = { state = park.new(), file = env.file, wait = 0 }
    self.pending = env.read(env.file) ~= nil -- a journal left by a game that closed while some were away

    function self.busy() return park.isOpen(self.state) or self.pending end

    -- A new world: what was away is returned from the journal.
    function self.reset()
        self.state, self.wait = park.new(), 0
        self.pending = env.read(env.file) ~= nil
    end

    local function backpack(pawn)
        local bag = g.backpack(pawn)
        return bag, bag and g.items(pawn, bag)
    end

    -- Puts the records' items back from the trading inventory into the backpack, each in its slot when that is free. find(record) gives the
    -- item's entity id in the trading inventory, or nil; an item that is not there counts as returned when absentIsDone (something else
    -- moved it), else it is waited for (a journal read before the world's inventories are filled). Returns the set of marks (entity id, or
    -- database id for a journal record) that are done, and how many were really moved.
    local function giveBack(ctx, bag, records, find, absentIsDone)
        local done, moved = {}, 0
        for _, r in ipairs(records) do
            local mark = r.id or r.key
            local id = find(r)
            if id == nil then
                done[mark] = absentIsDone or nil
            else
                local slot = g.slotFree(bag, r.slot) and r.slot or nil
                if g.move(ctx, id, bag, slot) or (slot and g.move(ctx, id, bag, nil)) then
                    done[mark] = true
                    moved = moved + 1
                end
            end
        end
        return done, moved
    end

    function self.before()
        if self.busy() then return end
        local pc, pawn = g.player()
        if not pawn then return end
        local bag, items = backpack(pawn)
        if not items then return end
        local keys = {}
        local marked = park.pick(items, function(it)
            local key, template = env.keyOf(pawn, it.id)
            if key and env.isFavorite(key, template) then keys[it.id] = key return true end
            return false
        end, math.huge)
        if #marked == 0 then return end
        local ctx, why = g.context(pc, pawn)
        if not (ctx and ctx.staging and ctx.stagingEntry and ctx.stagingEntry.dedicated) then
            env.log('favorites: not set aside for the game\'s Quick Deposit (' .. tostring(why or 'no trading inventory') .. ')')
            return
        end
        local parkable, left = park.pick(marked, function() return true end, g.freeSlots(ctx.staging))
        local records = {}
        for _, it in ipairs(parkable) do records[#records + 1] = { id = it.id, key = keys[it.id], template = it.template, slot = it.slot } end
        env.save(env.file, park.serialize(records)) -- the journal first: a crash from here on does not leave them away
        local moved = {}
        for _, r in ipairs(records) do
            if g.move(ctx, r.id, ctx.staging, nil) then moved[#moved + 1] = r end
        end
        if #moved ~= #records then env.save(env.file, park.serialize(moved)) end
        if left > 0 then
            local text = string.format('%d favorite%s could not be set aside from Quick Deposit: your trading inventory is full', left,
                left == 1 and '' or 's')
            env.log('favorites: ' .. text)
            g.showMessage(text)
        end
        if #moved == 0 then return end
        local _, after = backpack(pawn)
        park.open(self.state, moved, park.signature(after or {}))
        env.log(string.format('favorites: %d set aside for the game\'s Quick Deposit', #moved))
    end

    local function recover()
        self.wait = self.wait + 1
        if self.wait % 20 ~= 1 then return end -- once a second
        local pc, pawn = g.player()
        if not pawn then return end
        local ctx = g.context(pc, pawn)
        local bag = g.backpack(pawn)
        if not (ctx and ctx.staging and bag) then return end
        local records = park.parse(env.read(env.file))
        local here = {}
        for _, it in ipairs(g.items(pawn, ctx.staging) or {}) do
            local key = env.keyOf(pawn, it.id)
            if key then here[key .. ' ' .. it.template] = it.id end
        end
        local done, moved = giveBack(ctx, bag, records, function(r) return here[r.key .. ' ' .. r.template] end, false)
        local remaining = {}
        for _, r in ipairs(records) do
            if not done[r.key] then remaining[#remaining + 1] = r end
        end
        if moved > 0 then env.log(string.format('favorites: %d item(s) set aside by an earlier game put back in your backpack', moved)) end
        if #remaining == 0 or self.wait > 20 * R.RECOVER_TRIES then
            if #remaining > 0 then
                env.log(string.format('favorites: %d item(s) set aside by an earlier game were not found in your trading inventory', #remaining))
            end
            env.save(env.file, '')
            self.pending = false
        else
            env.save(env.file, park.serialize(remaining))
        end
    end

    function self.step()
        if self.pending then return recover() end
        if not park.isOpen(self.state) then return end
        local pc, pawn = g.player()
        if not pawn then return end
        local bag, items = backpack(pawn)
        if not (bag and items) then return end
        if not park.step(self.state, park.signature(items)) then return end
        local ctx = g.context(pc, pawn)
        if not (ctx and ctx.staging) then return end
        local records = self.state.open.parked
        local done = giveBack(ctx, bag, records, function(r) return g.holds(ctx.staging, r.id) and r.id or nil end, true)
        local left, gaveUp = park.returned(self.state, done)
        if gaveUp then
            local text = string.format('%d favorite%s could not be put back in your backpack and %s in your trading inventory', #gaveUp,
                #gaveUp == 1 and '' or 's', #gaveUp == 1 and 'is' or 'are')
            env.log('favorites: ' .. text)
            g.showMessage(text)
            env.save(env.file, park.serialize(gaveUp))
        elseif #left == 0 then
            env.save(env.file, '')
            env.log('favorites: put back in your backpack')
        else
            env.save(env.file, park.serialize(left))
        end
    end

    return self
end

return R
