-- Storage Sorter: the moves that set items aside in the player's bank and put them back (the rules are in Scripts/park.lua, read them first).
-- Two uses, each its own instance with its own journal file:
--   R.favorites(env): the backpack's favorites, kept out of the game's own Quick Deposit. before() runs when a Quick Deposit tap completes
--     (before the game's code): the favorites go to the bank. step() runs every 50 ms and puts them back when the deposit is over.
--   R.markers(env): the items of the Blacklist and Trash chests, kept out of the game's crafting and building. tick() runs every 100 ms (and
--     from the crafting hooks): while a crafting window or a picked piece makes a base the one the game pays from, the markers of that
--     base's list chests are in the bank; a few ticks after it stops they go back to their chests.
-- After a game that closed while some were away, step() returns them from the journal (found by database id in the bank, and, for an
-- earlier version's, in the trading inventory). busy() is true while that is waiting: the sorter's leftovers sweep must not run then, or it
-- would take the favorites an earlier version set aside in the trading inventory for a failed move's stacks.
--   env.park        Scripts/park.lua (the rules)
--   env.game        Scripts/game.lua (player, context, bank, backpack, items, freeSlots, move, holds, slotFree, showMessage, ...)
--   env.keyOf(pawn, id)       the item's database id as text and its template, or nil
--   env.file        the journal's path; env.read(path), env.save(path, text) (saving '' removes it); env.log(text)
-- Every set-aside, put-back, failure and give-up is logged, with the items' names (env.nameOf(template), optional) and, for markers, what made the
-- base the one the game pays from: the log is where a lost marker is traced. self.backAt is when something was last put back.
-- R.favorites also takes env.isFavorite(key, template); R.markers env.chests() (the list chests: { key, id, list, base }), env.watch()
-- (whether any list chest is known: nothing is looked at without), env.enabled(), env.use() (the set of the bases the game pays from).
local R = {}
R.RECOVER_TRIES = 30  -- seconds the journal is looked for in the bank (the world's inventories may fill in late)
R.RETRY_TICKS = 100   -- ticks before an item that would not move is tried again

-- The engine. env: park, game, file, read, save, log, keyOf, label (in the log), noun, why (what it is kept from), header (the
-- journal's first line), perSecond (how often step() runs), parkedText(n), homeText ("in your backpack"), pick(pawn) -> the records
-- to set aside now ({ id, key, template, slot, from, list, base }), homes(pawn) -> function(record) -> the inventories to put it back in, the
-- one it came from first, due(pawn, state) -> the records to put back now, signature(pawn) -> the backpack's signature, or nil.
function R.new(env)
    local g, park = env.game, env.park
    local self = { state = park.new(), file = env.file, wait = 0, tickNo = 0, failedAt = {}, stuck = {} }
    local function nameOf(template) return env.nameOf and env.nameOf(template) or template end
    -- "Healkit, Light Dart and 3 more": the names of the records, at most six
    local function namesOf(records)
        local out = {}
        for i, r in ipairs(records) do
            if i <= 6 then out[#out + 1] = nameOf(r.template) end
        end
        local text = table.concat(out, ', ')
        if #records > 6 then text = text .. string.format(' and %d more', #records - 6) end
        return text
    end
    local function told()
        if #self.journal > 0 then
            env.log(string.format('%s: %d item%s set aside by an earlier game %s waiting to be put back (%s)', env.label, #self.journal,
                #self.journal == 1 and '' or 's', #self.journal == 1 and 'is' or 'are', namesOf(self.journal)))
        end
    end
    local text = env.read(env.file)
    self.pending = text ~= nil -- a journal left by a game that closed while some were away
    self.journal = park.parse(text)
    self.failLogged = {}
    told()

    function self.busy() return self.pending end

    -- Everything set aside: what is kept track of, and what a journal of an earlier run still holds (the lists count them).
    function self.held()
        local list = {}
        for _, p in ipairs(self.state.open and self.state.open.parked or {}) do list[#list + 1] = p end
        for _, p in ipairs(self.stuck) do list[#list + 1] = p end
        if self.pending then
            for _, p in ipairs(self.journal) do list[#list + 1] = p end
        end
        return list
    end

    -- A new world: what was away is returned from the journal.
    function self.reset()
        self.state, self.wait, self.stuck, self.failedAt, self.told = park.new(), 0, {}, {}, nil
        local t = env.read(env.file)
        self.pending = t ~= nil
        self.journal = park.parse(t)
        self.failLogged = {}
        told()
    end

    -- The journal as it should be: what is kept track of, what was given up, and `extra`.
    local function save(extra)
        local all = {}
        for _, p in ipairs(self.state.open and self.state.open.parked or {}) do all[#all + 1] = p end
        for _, p in ipairs(self.stuck) do all[#all + 1] = p end
        for _, p in ipairs(extra or {}) do all[#all + 1] = p end
        env.save(env.file, park.serialize(all, env.header))
    end

    -- Puts the records' items back into their homes, each in its slot when that is free. find(record) gives the item's entity id where it
    -- is now, or nil; an item that is not there counts as returned when absentIsDone (something else moved it), else it is waited for (a
    -- journal read before the world's inventories are filled). With dropHomeless, an item that has no place left to go back to (its chest was
    -- dismantled or renamed, and no other chest of its kind is there) counts as done too, and stays where it is. Returns the set of marks
    -- (entity id, or database id for a journal record) that are done, and what was done: { moved (really moved), back (those records), elsewhere
    -- (how many went to another slot or chest than their own), homeless (records dropped), failed ({ [mark] = reason }) }.
    local function giveBack(ctx, pawn, records, find, absentIsDone, dropHomeless)
        local done, info = {}, { moved = 0, back = {}, elsewhere = 0, homeless = {}, failed = {} }
        if #records == 0 then return done, info end
        local homes = env.homes(pawn)
        for _, r in ipairs(records) do
            local mark = r.id or r.key
            local id = find(r)
            if id == nil then
                done[mark] = absentIsDone or nil
            else
                local places = homes(r)
                if #places == 0 then
                    if dropHomeless then
                        done[mark] = true
                        info.homeless[#info.homeless + 1] = r
                    else
                        info.failed[mark] = 'no chest of its kind to go back to'
                    end
                end
                for i, inv in ipairs(places) do
                    local slot = (i == 1 and g.slotFree(inv, r.slot)) and r.slot or nil
                    local ok = g.move(ctx, id, inv, slot)
                    local ownSlot = ok and slot ~= nil
                    if not ok and slot then ok = g.move(ctx, id, inv, nil) end
                    if ok then
                        done[mark] = true
                        info.moved = info.moved + 1
                        info.back[#info.back + 1] = r
                        if i > 1 or not ownSlot then info.elsewhere = info.elsewhere + 1 end
                        info.failed[mark] = nil
                        break
                    end
                    info.failed[mark] = 'the game refused the move (no room?)'
                end
            end
        end
        return done, info
    end

    -- One line for what was put back (names, how many in another slot or chest), and the time of it (self.backAt).
    local function toldBack(info, text)
        if info.moved == 0 then return end
        self.backAt = os.time()
        env.log(string.format('%s: %s: %d %s (%s)%s', env.label, text, info.moved, env.homeText, namesOf(info.back),
            info.elsewhere > 0 and string.format(', %d in another slot or chest than before', info.elsewhere) or ''))
    end

    -- Says once for each item why it could not go back yet (the loop tries every tick; the give-up says the rest).
    local function toldFailed(records, done, info)
        for _, r in ipairs(records) do
            local mark = r.id or r.key
            if not done[mark] and info.failed[mark] and not self.failLogged[mark] then
                self.failLogged[mark] = true
                env.log(string.format('%s: %s could not be put back yet: %s', env.label, nameOf(r.template), info.failed[mark]))
            end
        end
    end

    -- Sets aside what env.pick finds: the journal first (a crash from here on does not leave them away), then into the bank.
    function self.set()
        if self.pending then return end
        local pc, pawn = g.player()
        if not pawn then return end
        local picks = {}
        for _, r in ipairs(env.pick(pawn)) do
            if (self.failedAt[r.id] or -math.huge) + R.RETRY_TICKS <= self.tickNo then picks[#picks + 1] = r end
        end
        if #picks == 0 then
            self.told = nil
            return
        end
        local ctx, why = g.context(pc, pawn)
        local bank = g.bank(pawn)
        if not (ctx and bank) then
            local reason = tostring(why or 'no bank found')
            if self.lastWhy ~= reason then
                self.lastWhy = reason
                env.log(env.label .. ': not set aside from ' .. env.why .. ' (' .. reason .. ')')
            end
            return
        end
        self.lastWhy = nil
        local parkable, left = park.pick(picks, function() return true end, g.freeSlots(bank))
        if left > 0 and not self.told then
            self.told = true
            local text = string.format('%d %s%s could not be set aside from %s: your bank is full', left, env.noun, left == 1 and '' or 's', env.why)
            env.log(env.label .. ': ' .. text)
            g.showMessage(text)
        end
        if #parkable == 0 then return end
        save(parkable)
        local moved = {}
        for _, r in ipairs(parkable) do
            if g.move(ctx, r.id, bank, nil) then
                moved[#moved + 1] = r
            else
                self.failedAt[r.id] = self.tickNo
                if not self.failLogged[r.id] then
                    self.failLogged[r.id] = true
                    env.log(string.format('%s: %s could not be set aside from %s: the game refused the move into your bank', env.label,
                        nameOf(r.template), env.why))
                end
            end
        end
        if #moved ~= #parkable then save(moved) end
        if #moved == 0 then return end
        park.open(self.state, moved, env.signature(pawn))
        env.log(string.format('%s: %s (%s)%s', env.label, env.parkedText(#moved), namesOf(moved), env.reason and env.reason() or ''))
    end

    local function recover()
        self.wait = self.wait + 1
        if self.wait % env.perSecond ~= 1 then return end -- once a second
        local pc, pawn = g.player()
        if not pawn then return end
        local ctx, bank = g.context(pc, pawn), g.bank(pawn)
        if not (ctx and bank) then return end
        local here = {}
        local function scan(inv)
            for _, it in ipairs(g.items(pawn, inv) or {}) do
                local key = env.keyOf(pawn, it.id)
                if key then here[key .. ' ' .. it.template] = it.id end
            end
        end
        scan(bank)
        if ctx.staging and ctx.stagingEntry and ctx.stagingEntry.dedicated then scan(ctx.staging) end -- an earlier version set favorites aside there
        local done, info = giveBack(ctx, pawn, self.journal, function(r) return here[r.key .. ' ' .. r.template] end, false)
        local remaining = {}
        for _, r in ipairs(self.journal) do
            if not done[r.key] then remaining[#remaining + 1] = r end
        end
        self.journal = remaining
        toldBack(info, 'put back (set aside by an earlier game)')
        if #remaining == 0 or self.wait > env.perSecond * R.RECOVER_TRIES then
            if #remaining > 0 then
                env.log(string.format('%s: %d item(s) set aside by an earlier game were not put back (not found in your bank, or their chest is gone)',
                    env.label, #remaining))
            end
            env.save(env.file, '')
            self.pending = false
        else
            env.save(env.file, park.serialize(remaining, env.header))
        end
    end

    -- What was given up (stays in the bank, and in the journal, and the lists count it) is looked at again every ten seconds: taken out of
    -- the bank by hand, it is forgotten (the lists stop counting it); with its chest gone, the item stays in the bank, said once; else
    -- tried again (a chest that was full may have room now).
    local function reviewStuck()
        local pc, pawn = g.player()
        if not pawn then return end
        local ctx, bank = g.context(pc, pawn), g.bank(pawn)
        if not (ctx and bank) then return end
        local before = #self.stuck
        local done, info = giveBack(ctx, pawn, self.stuck, function(r) return g.holds(bank, r.id) and r.id or nil end, true, env.dropHomeless)
        local keep, gone = {}, {}
        for _, p in ipairs(self.stuck) do
            if done[p.id] then
                gone[#gone + 1] = p
            else
                keep[#keep + 1] = p
            end
        end
        if #keep == before then return end
        self.stuck = keep
        toldBack(info, 'put back (could not be before)')
        if #info.homeless > 0 then
            local text = string.format('%d %s%s stays in your bank: the chest %s was in is gone, and so is its list entry', #info.homeless, env.noun,
                #info.homeless == 1 and '' or 's', #info.homeless == 1 and 'it' or 'they')
            env.log(env.label .. ': ' .. text .. ' (' .. namesOf(info.homeless) .. ')')
            g.showMessage(text)
        end
        local taken = #gone - info.moved - #info.homeless
        if taken > 0 then
            env.log(string.format('%s: %d item%s that could not be put back before %s gone from your bank (taken out by hand): forgotten', env.label,
                taken, taken == 1 and '' or 's', taken == 1 and 'is' or 'are'))
        end
        save()
    end

    function self.step()
        self.tickNo = self.tickNo + 1
        if self.pending then return recover() end
        if #self.stuck > 0 and self.tickNo % (env.perSecond * 10) == 0 then reviewStuck() end
        if not park.isOpen(self.state) then return end
        local pc, pawn = g.player()
        if not pawn then return end
        local due = env.due(pawn, self.state)
        if #due == 0 then return end
        local ctx, bank = g.context(pc, pawn), g.bank(pawn)
        if not (ctx and bank) then return end
        local done, info = giveBack(ctx, pawn, due, function(r) return g.holds(bank, r.id) and r.id or nil end, true)
        local left, gaveUp = park.returned(self.state, done, due)
        toldBack(info, 'put back')
        toldFailed(due, done, info)
        if gaveUp then
            for _, p in ipairs(gaveUp) do self.stuck[#self.stuck + 1] = p end
            local text = string.format('%d %s%s could not be put back %s and %s in your bank', #gaveUp, env.noun, #gaveUp == 1 and '' or 's',
                env.homeText, #gaveUp == 1 and 'is' or 'are')
            env.log(env.label .. ': ' .. text .. ' (' .. namesOf(gaveUp) .. ')')
            g.showMessage(text)
        elseif info.moved == 0 and #left == 0 then
            env.log(env.label .. ': nothing to put back: the items are no longer in your bank')
        end
        save()
    end

    return self
end

-- ---- the favorites ------------------------------------------------------------------------------------------------------------------
function R.favorites(env)
    local g, park = env.game, env.park
    local function backpack(pawn)
        local bag = g.backpack(pawn)
        return bag, bag and g.items(pawn, bag)
    end
    local run = R.new({
        park = park, game = g, file = env.file, read = env.read, save = env.save, log = env.log, keyOf = env.keyOf,
        label = 'favorites', noun = 'favorite', why = 'Quick Deposit', header = park.FAVORITES_HEADER, perSecond = 20, nameOf = env.nameOf,
        homeText = 'in your backpack',
        parkedText = function(n) return string.format('%d set aside for the game\'s Quick Deposit', n) end,
        pick = function(pawn)
            local _, items = backpack(pawn)
            local out = {}
            for _, it in ipairs(items or {}) do
                local key, template = env.keyOf(pawn, it.id)
                if key and env.isFavorite(key, template) then
                    out[#out + 1] = { id = it.id, key = key, template = it.template, slot = it.slot }
                end
            end
            return out
        end,
        signature = function(pawn)
            local _, items = backpack(pawn)
            return park.signature(items or {})
        end,
        homes = function(pawn)
            local bag = backpack(pawn)
            return function() return { bag } end
        end,
        due = function(pawn, st)
            local bag, items = backpack(pawn)
            if not (bag and items) then return {} end
            if not park.step(st, park.signature(items)) then return {} end
            return st.open.parked
        end,
    })
    local set = run.set
    -- A Quick Deposit tap completed (before the game's code): the favorites go to the bank, unless some are away already.
    function run.before()
        if run.busy() or park.isOpen(run.state) then return end
        run.failedAt = {}
        set()
    end
    return run
end

-- ---- the markers --------------------------------------------------------------------------------------------------------------------
function R.markers(env)
    local g, park = env.game, env.park
    local inUse = {} -- the bases the game could pay from this tick: { [console entity id] = true }
    local reasonText = '' -- what made them so, for the log ("; crafting in base 123")
    local run = R.new({
        park = park, game = g, file = env.file, read = env.read, save = env.save, log = env.log, keyOf = env.keyOf,
        label = 'chest lists', noun = 'marker', why = 'crafting and building', header = park.MARKERS_HEADER, perSecond = 10, dropHomeless = true,
        nameOf = env.nameOf, reason = function() return reasonText end,
        homeText = 'in the Blacklist and Trash chests',
        parkedText = function(n) return string.format('%d item%s of the Blacklist and Trash chests set aside while you craft or build', n, n == 1 and '' or 's') end,
        pick = function(pawn)
            local out = {}
            for _, c in ipairs(env.chests()) do
                if inUse[c.base] then
                    local inv = g.inventoryAt(c.id)
                    for _, it in ipairs(inv and g.items(pawn, inv) or {}) do
                        local key = env.keyOf(pawn, it.id)
                        if key then
                            out[#out + 1] = { id = it.id, key = key, template = it.template, slot = it.slot, from = c.key, list = c.list, base = c.base }
                        end
                    end
                end
            end
            return out
        end,
        signature = function() return nil end,
        homes = function(pawn)
            local chests = g.listChests(pawn) -- read again: the inventories as they are now
            return function(r)
                local list = {}
                for _, c in ipairs(chests) do
                    if c.key == r.from then list[#list + 1] = c.inv end
                end
                for _, c in ipairs(chests) do -- the chest is gone or full: another of the same kind, in the same base when that is known
                    if c.key ~= r.from and c.list == r.list and (r.base == nil or c.base == r.base) then list[#list + 1] = c.inv end
                end
                return list
            end
        end,
        due = function(_, st) return park.due(st, function(p) return inUse[p.base] == true end) end,
    })
    -- One look: markers of the bases in use are set aside, those of a base no longer in use come back. Nothing is read while no list chest
    -- is known and nothing is away or given up.
    function run.tick()
        if run.busy() then return run.step() end -- a journal of an earlier game: just returned
        if not (park.isOpen(run.state) or #run.stuck > 0 or env.watch()) then return end
        local text
        if env.enabled() then inUse, text = env.use() else inUse = {} end
        reasonText = text and ('; ' .. text) or ''
        run.set()
        run.step()
    end
    return run
end

return R
