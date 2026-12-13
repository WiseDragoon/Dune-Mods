-- Storage Sorter: building with every base's storage. The rules, pure Lua (tests/supply_test.lua).
--
-- The game's own "build from storage" pays for a piece from the player's inventories and the storage of the base whose
-- land the build preview stands in (live 2026-12-03: the build component's m_ConnectedTotem, and its resources
-- handler's m_SubscribedResourcesInventories: backpack, hotbar, equipment, the console's own inventory and the base's
-- chests). When those lack the selected piece's materials, the mod brings them from the player's other bases' chests
-- and storage containers into this base's storage, before the player builds: the game's own checks, its "Required
-- Materials" count and its charging then work as always. main.lua runs it, game.lua reads and moves.
local M = {}

M.STRUCTURES, M.PLACEABLES = 0, 1 -- EBuildingMode (BuildingSystemBrushHandler.m_BuildingMode)

-- How many pieces' worth to keep here: structures (walls, foundations) are built by the dozen and DragBuild drags whole
-- areas, so `stock`; placeables (fabricators, generators) go one at a time, so one.
function M.pieces(mode, stock)
    if mode == M.PLACEABLES then return 1 end
    return math.max(1, math.floor(stock or 1))
end

-- The game's cost of one piece: the build table's amount times the world's BuildingCostMultiplier (checked live
-- 2026-12-03 at 0.2: 220 Cobalt Paste shown as 44, 150 Silicone Block as 30). Rounded up (a fraction of an item is
-- never free: bringing one more is harmless), float noise aside (220 x 0.2000000030 is 44, not 45). Multiplier 0 is a
-- real setting (the user's world, 2026-12-12: free building): nothing is charged, an empty cost. nil or bad: the table's.
function M.cost(base, multiplier)
    local m = (type(multiplier) == 'number' and multiplier >= 0) and multiplier or 1
    local out = {}
    if m == 0 then return out end
    for template, n in pairs(base or {}) do
        if type(n) == 'number' and n > 0 then out[template] = math.max(1, math.ceil(n * m - 1e-4)) end
    end
    return out
end

-- What to bring: { template = amount } for the items of the cost (per piece) that are below their refill level: fewer
-- than half `pieces` pieces' worth (at least one piece). Each is brought up to `pieces` pieces' worth. have: what the
-- game counts now ({ template = amount }).
function M.wants(cost, have, pieces)
    local refill = math.max(1, math.ceil(pieces / 2))
    local out = {}
    for template, per in pairs(cost or {}) do
        local h = have[template] or 0
        if per > 0 and h < per * refill then out[template] = per * pieces - h end
    end
    return out
end

-- The stacks to take `amount` of an item from: the base holding the most of it first, its biggest stacks first (the
-- fewest moves), the last one in part. sources: { { label, storages = { { id, items = { { id, template, count } } } } } }.
-- Returns { { base, storage, id, template, count (to take), stack (its count) } } and how many they hold together.
function M.pick(sources, template, amount)
    local bases = {}
    for _, b in ipairs(sources or {}) do
        local total, stacks = 0, {}
        for _, s in ipairs(b.storages or {}) do
            for _, it in ipairs(s.items or {}) do
                if it.template == template and it.count > 0 then
                    total = total + it.count
                    stacks[#stacks + 1] = { storage = s, item = it }
                end
            end
        end
        if total > 0 then bases[#bases + 1] = { base = b, total = total, stacks = stacks } end
    end
    table.sort(bases, function(x, y)
        if x.total ~= y.total then return x.total > y.total end
        return tostring(x.base.label) < tostring(y.base.label)
    end)
    local picks, found = {}, 0
    for _, b in ipairs(bases) do
        table.sort(b.stacks, function(x, y)
            if x.item.count ~= y.item.count then return x.item.count > y.item.count end
            return tostring(x.item.id) < tostring(y.item.id)
        end)
        for _, st in ipairs(b.stacks) do
            if found >= amount then break end
            local take = math.min(st.item.count, amount - found)
            picks[#picks + 1] = { base = b.base, storage = st.storage, id = st.item.id, template = template, count = take,
                stack = st.item.count }
            found = found + take
        end
        if found >= amount then break end
    end
    return picks, found
end

-- Where a brought item goes in this base, best first: the storages holding it (it is merged onto its stack there),
-- the most first, then those with the most free slots. storages: { { id, slots, items, specialized } }; full ones are
-- left out, and so is a specialized storage (Ice and Blood: it takes only some items) that doesn't hold the item yet, and so is
-- the player's own (`own`: a chest named for nothing in the game, left alone whatever it holds).
function M.destinations(storages, template)
    local list = {}
    for _, s in ipairs(storages or {}) do
        local held, used = 0, 0
        for _, it in ipairs(s.items or {}) do
            used = used + 1
            if it.template == template then held = held + it.count end
        end
        local free = math.max(0, (s.slots or 0) - used)
        if not s.own and (held > 0 or (free > 0 and not s.specialized)) then list[#list + 1] = { storage = s, held = held, free = free } end
    end
    table.sort(list, function(a, b)
        if a.held ~= b.held then return a.held > b.held end
        if a.free ~= b.free then return a.free > b.free end
        return tostring(a.storage.id) < tostring(b.storage.id)
    end)
    local out = {}
    for i, d in ipairs(list) do out[i] = d.storage end
    return out
end

-- Where a lent stack goes in this base: a storage without that item first, the most free slots first (a stack moved
-- where the item is merges with it: 468 lent Thermoelectric Coolers took the base's own 5 home with them, live
-- 2026-12-03), then those holding it (the merge then accounted for: M.afterMerge).
function M.loanDestinations(storages, template)
    local without, with = {}, {}
    for _, s in ipairs(storages or {}) do
        local held, used = 0, 0
        for _, it in ipairs(s.items or {}) do
            used = used + 1
            if it.template == template then held = held + it.count end
        end
        local free = math.max(0, (s.slots or 0) - used)
        if s.own then
            -- the player's own: left alone, as a place to put anything
        elseif held == 0 and free > 0 then
            if not s.specialized then without[#without + 1] = { storage = s, n = free } end -- it takes only some items
        elseif held > 0 then with[#with + 1] = { storage = s, n = held } end
    end
    local function order(a, b)
        if a.n ~= b.n then return a.n > b.n end
        return tostring(a.storage.id) < tostring(b.storage.id)
    end
    table.sort(without, order)
    table.sort(with, order)
    local out = {}
    for _, d in ipairs(without) do out[#out + 1] = d.storage end
    for _, d in ipairs(with) do out[#out + 1] = d.storage end
    return out
end

-- After a lent stack (movedId, movedCount) went into a storage: which stack holds it now, and how much of that stack is
-- the base's own (kept when it goes home). before: { [id] = count } of the item's stacks there before the move; after:
-- { { id, count } } after. The game keeps the moved stack's id (468 + 5 = 473 under the lent id, live); a merge into
-- the other stack is found by its growth; else the biggest stack, all of before counted as the base's own.
function M.afterMerge(before, after, movedId, movedCount)
    local own = 0
    for _, c in pairs(before or {}) do own = own + c end
    for _, x in ipairs(after or {}) do
        if x.id == movedId then return x.id, math.max(0, x.count - movedCount) end
    end
    for _, x in ipairs(after or {}) do
        local was = before[x.id]
        if was and x.count - was == movedCount then return x.id, was end
    end
    local best
    for _, x in ipairs(after or {}) do if not best or x.count > best.count then best = x end end
    if best then return best.id, own end
end

-- 1234567 -> "1,234,567" (the game's own way of writing amounts).
function M.amount(n)
    local s = tostring(math.floor(n))
    local sign, digits = s:match('^(-?)(%d+)$')
    if not digits then return s end
    return sign .. digits:reverse():gsub('(%d%d%d)', '%1,'):reverse():gsub('^,', '')
end

-- The message after bringing: "Brought from your base 2.7 km away, for the Spice-Powered Generator: 28 Silicone
-- Block, 42 Spice Melange", one line per base, then a line for what the other bases lack.
-- brought: { { from (a base's label), name (the item's), count } } in the order brought; short: { names }.
function M.message(piece, brought, short)
    local lines, order, byBase = {}, {}, {}
    for _, b in ipairs(brought or {}) do
        if not byBase[b.from] then
            byBase[b.from] = {}
            order[#order + 1] = b.from
        end
        byBase[b.from][#byBase[b.from] + 1] = M.amount(b.count) .. ' ' .. b.name
    end
    for _, from in ipairs(order) do
        lines[#lines + 1] = string.format('Brought from %s, for the %s: %s', from, piece, table.concat(byBase[from], ', '))
    end
    if short and #short > 0 then
        lines[#lines + 1] = string.format('Not enough %s in your other bases', table.concat(short, ', '))
    end
    return table.concat(lines, '\n')
end

-- A base's name in messages: the name given to its Sub-Fief Console in Manage, else how far it is ("your base 2.7 km
-- away"). distanceM: metres from the player.
function M.baseLabel(customName, distanceM)
    if customName and customName ~= '' and customName:sub(1, 2) ~= '##' then return customName end
    if distanceM >= 1000 then return string.format('your base %.1f km away', distanceM / 1000) end
    return string.format('your base %d m away', math.floor(distanceM + 0.5))
end

-- ---- crafting ------------------------------------------------------------------------------------------------------
-- Crafting counts all the player's bases (the user, 2026-12-03: enable the buttons, pull the materials for the order).
-- While a station's window is open, its counts (the game's own map, Scripts/craftcache.lua) are set to this base's and the
-- other bases' together, for the shown recipe's ingredients: Craft, Craft Amount and Max follow. Orders can't be caught
-- before the game acts on them when they come from keys (live 2026-12-03: a Craft Amount confirmed by keys called none
-- of the window's button functions, and crafted nothing), so the materials are lent ahead: once a recipe has been shown
-- for LEND_AFTER (or the craft amount box opens over it, or a button is clicked), what this base lacks for the most the
-- window allows is moved here, whole stacks (moves are no player actions), and what is left of them goes back to where
-- it came from when another recipe is shown or the window closes, once the station is idle. The game's server crafts
-- from real items only: an order the bases can't pay does nothing (tested live).

-- A grade a recipe doesn't have holds 9999 of Spice Melange and Plastanium Ingot (the "9,999 materials" in the
-- crafting window; MODDING-NOTES, "SpiceVendor's augment grades"): never counted.
M.PLACEHOLDER = 9999
M.OTHERS_EVERY = 8 -- ticks between readings of the other bases (2 s; some 50 storages: 5 ms)
M.LEND_AFTER = 4   -- ticks a recipe must stay shown before its materials are brought (1 s: browsing brings nothing)

-- The recipe the window shows (st.recipe), from the game's CraftingPanel:OnRecipeSelected: every selection, the
-- window's own too. rec: { recipe (row name; 'None' when nothing), quality }.
function M.recipeSelected(st, rec)
    if not rec or rec.recipe == 'None' or rec.recipe == '' then
        st.recipe = nil
        return
    end
    st.recipe = rec
end

-- What the window should count for each ingredient: this base and the backpack (mine) and the other bases.
function M.shownCounts(per, mine, others)
    local out = {}
    for t in pairs(per or {}) do out[t] = (mine[t] or 0) + (others[t] or 0) end
    return out
end

-- How many crafts counts pay for (the game's Max): the scarcest ingredient; water too when the recipe needs some
-- (water = { need, have }, the window's).
function M.maxCrafts(per, counts, water)
    local n
    for t, p in pairs(per or {}) do
        if p > 0 then
            local k = math.floor((counts[t] or 0) / p)
            if not n or k < n then n = k end
        end
    end
    if water and (water.need or 0) > 0 then
        local k = math.floor((water.have or 0) / water.need)
        if not n or k < n then n = k end
    end
    return n or 0
end

-- What `amount` crafts need brought: amount x the cost beyond this base's storages.
function M.orderNeeds(per, amount, base)
    local out = {}
    for t, p in pairs(per or {}) do
        local need = amount * p - (base[t] or 0)
        if need > 0 then out[t] = need end
    end
    return out
end

-- Which whole stacks to lend for `amount` of an item: the smallest single stack covering it, else the biggest first
-- until covered. sources as for M.pick. Returns { { base, storage, id, template, count } } and what they hold together.
function M.lend(sources, template, amount)
    local stacks = {}
    for _, b in ipairs(sources or {}) do
        for _, s in ipairs(b.storages or {}) do
            for _, it in ipairs(s.items or {}) do
                if it.template == template and it.count > 0 then stacks[#stacks + 1] = { base = b, storage = s, item = it } end
            end
        end
    end
    local best
    for _, x in ipairs(stacks) do
        if x.item.count >= amount and (not best or x.item.count < best.item.count
            or (x.item.count == best.item.count and tostring(x.item.id) < tostring(best.item.id))) then best = x end
    end
    local picks, total = {}, 0
    local function take(x)
        picks[#picks + 1] = { base = x.base, storage = x.storage, id = x.item.id, template = template, count = x.item.count }
        total = total + x.item.count
    end
    if best then
        take(best)
        return picks, total
    end
    table.sort(stacks, function(a, b)
        if a.item.count ~= b.item.count then return a.item.count > b.item.count end
        return tostring(a.item.id) < tostring(b.item.id)
    end)
    for _, x in ipairs(stacks) do
        if total >= amount then break end
        take(x)
    end
    return picks, total
end

-- Lent stacks are recorded before they move (write-ahead, as the Storage Terminal's terminal.txt), by what lasts across
-- loads: the stack's database id, its storage (that inventory's entity id) and base, the base it was lent to, and how
-- much of the stack is that base's own (merged with it: stays). A crash or a quit with a recipe shown leaves them lent:
-- the next session sends them home (st.pending). One line each:
-- "<db> <origin storage> <origin base> <lent to base> <own>".
function M.serializeLoans(loans)
    local lines = {}
    for _, l in ipairs(loans or {}) do
        if l.db then
            lines[#lines + 1] = string.format('%s %s %s %s %d', l.db, l.origin or '-', tostring(l.originBase), tostring(l.base),
                l.keep or 0)
        end
    end
    table.sort(lines)
    return table.concat(lines, '\n') .. (#lines > 0 and '\n' or '')
end

function M.parseLoans(text)
    local out = {}
    for line in (text or ''):gmatch('[^\n]+') do
        local db, origin, originBase, base, keep = line:match('^(%x+) (%S+) (%S+) (%S+) ?(%d*)$')
        if db then
            out[#out + 1] = { db = db, origin = origin ~= '-' and origin or nil,
                originBase = tonumber(originBase) or originBase, base = tonumber(base) or base, keep = tonumber(keep) or 0 }
        end
    end
    return out
end

-- Sends a lent stack home: all of it, or (merged with the base's own) the part beyond `keep`, split off through the
-- player's staging inventory (G.bring: a few player actions; budget.splits limits them per tick). stack: { id, template,
-- count } where it is now, in storage `from`; homes: inventories, best first. Returns 'done', 'gone' (nothing of the
-- loan left: used up) or 'later'.
M.SPLITS_PER_TICK = 2 -- each split home is up to 4 player actions; more than 10 in a frame gets the player kicked
local function sendHome(g, ctx, stack, from, keep, homes, budget)
    local give = stack.count - (keep or 0)
    if give <= 0 then return 'gone' end
    if (keep or 0) == 0 then
        for _, inv in ipairs(homes) do
            if g.move(ctx, stack.id, inv) then return 'done' end
        end
        return 'later'
    end
    if budget.splits <= 0 then return 'later' end
    budget.splits = budget.splits - 1
    local r = g.bring(g.opsFor(ctx), { id = stack.id, template = stack.template, count = stack.count }, give, from.inv, homes, nil, {})
    if r and (r.got or 0) >= give and (r.stuck or 0) == 0 then return 'done' end
    return 'later'
end

local function persist(st)
    if not st.io then return end
    local all = {}
    for _, l in ipairs(st.loans or {}) do all[#all + 1] = l end
    for _, l in ipairs(st.pending or {}) do all[#all + 1] = l end
    local text = M.serializeLoans(all)
    if text ~= st.savedLoans and st.io.save(text) then st.savedLoans = text end
end
M.persistLoans = persist

-- Stacks lent in an earlier session (st.pending) go home: each found by its database id in the base it was lent to, and
-- moved to its own storage, else another of its base. Not found there: used up, or moved by the player: dropped.
local function sendPendingHome(g, st, log)
    if not st.pending or #st.pending == 0 then return end
    local pc, pawn = g.player()
    if not pawn then return end
    local ctx = g.context(pc, pawn)
    if not ctx then return end
    local keep, budget = {}, { splits = M.SPLITS_PER_TICK }
    for _, l in ipairs(st.pending) do
        local stack, from
        for _, s in ipairs(g.baseStorages(pawn, l.base)) do
            for _, it in ipairs(s.items or {}) do
                if g.itemDb(pawn, it.id) == l.db then stack, from = it, s end
            end
        end
        if stack then
            local homes = {}
            local olds = g.baseStorages(pawn, l.originBase)
            for _, s in ipairs(olds) do if l.origin and g.inventoryKey(s.inv) == l.origin then homes[#homes + 1] = s.inv end end
            for _, s in ipairs(M.destinations(olds, stack.template)) do homes[#homes + 1] = s.inv end
            local count = stack.count - (l.keep or 0)
            local r = sendHome(g, ctx, stack, from, l.keep, homes, budget)
            if r == 'done' then
                log(string.format('a stack lent for crafting in an earlier session went home: %d %s', count, g.itemName(stack.template)))
            elseif r == 'later' then
                keep[#keep + 1] = l
            end
        end
    end
    st.pending = keep
    persist(st)
end

-- The open crafting window with its recipe: { w (G.craftWindow), sel, key, per (one craft's cost), all (every item the
-- window counts: the station's recipes' ingredients and this recipe's), name }, or nil.
local function viewOf(g, w, sel, r)
    for _, n in pairs(r.base) do if n >= M.PLACEHOLDER then return nil end end
    local per = M.cost(r.base, g.craftingMultiplier())
    local all = {}
    for t in pairs(g.stationIngredients() or {}) do all[t] = true end
    for t in pairs(per) do all[t] = true end
    return { w = w, sel = sel, key = sel.recipe .. '#' .. tostring(sel.quality), per = per, all = all, name = g.itemName(r.outcome) }
end

local function craftView(g, st)
    local w = g.craftWindow()
    if not w then return nil end
    -- the recipe: the one last selected when the window's title is its item, else found by the title (no selection seen)
    local sel = st.recipe
    local r = sel and g.recipe(sel.recipe, sel.quality)
    if not (r and r.outcome and g.itemName(r.outcome) == w.title) then
        sel = g.recipeByTitle(w.title)
        r = sel and g.recipe(sel.recipe, sel.quality)
        if not (r and r.outcome) then return nil end
    end
    return viewOf(g, w, sel, r)
end

-- Lent stacks go home (once their station is idle, a tick after the last lending): each to the storage it came from,
-- else another of its base. Those of base `keepBase` stay (its window is open), unless `unneeded` is given: then only
-- the ones whose item isn't in it go (to make room). A stack no longer in its base was used up (or moved): dropped.
local function returnLoans(g, st, log, keepBase, unneeded)
    if #st.loans == 0 then return end
    if not unneeded and (st.tickNo or 0) <= (st.loanTick or 0) then return end
    if g.stationIdle(st.loanStation) == false then return end
    local pc, pawn = g.player()
    if not pawn then return end
    local ctx = g.context(pc, pawn)
    if not ctx then return end
    local keep, moved, budget = {}, 0, { splits = M.SPLITS_PER_TICK }
    for _, loan in ipairs(st.loans) do
        local stays = loan.base == keepBase and (not unneeded or unneeded[loan.template])
        local stack, from
        if not stays then
            for _, s in ipairs(g.baseStorages(pawn, loan.base)) do
                for _, it in ipairs(s.items or {}) do if it.id == loan.id then stack, from = it, s end end
            end
        end
        if stays then
            keep[#keep + 1] = loan
        elseif stack then
            local r = sendHome(g, ctx, stack, from, loan.keep, loan.homes, budget)
            if r == 'done' then
                moved = moved + 1
                st.othersAt = nil -- the other bases' totals changed: read again before they are shown
            elseif r == 'later' then
                loan.tries = (loan.tries or 0) + 1
                if loan.tries < 40 or budget.splits <= 0 then
                    keep[#keep + 1] = loan
                else
                    log(string.format('a lent stack of %s found no room back in %s; it stays here', loan.name, loan.from))
                end
            end
        end
    end
    st.loans = keep
    persist(st)
    return moved
end

-- Lends what this base lacks for the most the window allows (the window's counts, water too), whole stacks from the
-- other bases into this base's storages; stacks already lent count as here. When this base has no room, the lent stacks
-- this recipe doesn't use go home first. Nothing when the game's Craft button is off even so. st.lentFor = the recipe
-- lent for.
local function lendFor(g, cfg, st, v, log, warn)
    st.lentFor = v.key
    if g.craftAllowed() == false then return end -- the game won't craft it even with every base counted
    local counts = g.craftCacheCounts() or {}
    local amount = M.maxCrafts(v.per, counts, v.w.water)
    if amount < 1 then return end
    local dests = g.baseStorages(v.w.pawn, v.w.totem)
    local needs = M.orderNeeds(v.per, amount, g.totalsOf(dests))
    if next(needs) == nil then return end
    local bases = g.otherBases(v.w.pawn, v.w.totem)
    for _, b in ipairs(bases) do b.label = M.baseLabel(b.name, b.distance) end
    local ctx, why = g.context(v.w.pc, v.w.pawn)
    if not ctx then return warn('crafting with every base\'s storage is off: ' .. tostring(why)) end
    local list = {}
    for t, need in pairs(needs) do list[#list + 1] = { template = t, need = need } end
    table.sort(list, function(a, b) return a.template < b.template end)
    local roomMade = false
    for _, x in ipairs(list) do
        local name = g.itemName(x.template)
        local picks = M.lend(bases, x.template, x.need)
        for _, p in ipairs(picks) do
            local homes = { p.storage.inv }
            for _, s in ipairs(M.destinations(p.base.storages, x.template)) do
                if s ~= p.storage then homes[#homes + 1] = s.inv end
            end
            -- recorded before it moves (a crash in between leaves a record of a stack still home: dropped next time)
            local loan = { id = p.id, template = x.template, name = name, base = v.w.totem, from = p.base.label, homes = homes,
                db = g.itemDb(v.w.pawn, p.id), origin = g.inventoryKey(p.storage.inv), originBase = p.base.totem }
            st.loans[#st.loans + 1] = loan
            persist(st)
            local function place()
                for _, d in ipairs(M.loanDestinations(dests, x.template)) do
                    local before = {}
                    for _, it in ipairs(d.items or {}) do if it.template == x.template then before[it.id] = it.count end end
                    if g.move(ctx, p.id, d.inv) then
                        -- merged with the base's own stack of it? which stack holds the loan now, and the base's part
                        local after = {}
                        for _, it in ipairs(g.items(v.w.pawn, d.inv) or {}) do
                            if it.template == x.template then after[#after + 1] = { id = it.id, count = it.count } end
                        end
                        local id, own = M.afterMerge(before, after, p.id, p.count)
                        if id and (id ~= loan.id or own > 0) then
                            loan.id, loan.keep, loan.db = id, own, g.itemDb(v.w.pawn, id) or loan.db
                            persist(st)
                        end
                        return d
                    end
                end
            end
            local placed = place()
            if not placed and not roomMade then
                roomMade = true
                table.remove(st.loans)
                if (returnLoans(g, st, log, v.w.totem, v.per) or 0) > 0 then
                    dests = g.baseStorages(v.w.pawn, v.w.totem)
                    st.loans[#st.loans + 1] = loan
                    persist(st)
                    placed = place()
                    if not placed then table.remove(st.loans) end
                end
                if not placed then persist(st) end
            elseif not placed then
                table.remove(st.loans)
                persist(st)
            end
            if not placed then
                warn(string.format('no room in this base to bring %s for %s', name, v.name))
                break
            end
            placed.items = g.items(v.w.pawn, placed.inv) or placed.items
            st.othersAt = nil -- the other bases' totals changed: read again before they are shown
            if cfg.logMoves then
                log(string.format('lent: %d %s from %s (%s), for %s (up to %d)', p.count, name, p.base.label, p.storage.label,
                    v.name, amount))
            end
        end
    end
    st.loanTick = st.tickNo or 0
    st.loanStation = v.w.comp
end

local function silent() end -- the warn of the calls that must say nothing (the frame's own: craftTick says it)

-- A refused write of the window's counts, said once each time the window opens (st.refusedShown, cleared when it
-- closes: craftTick) with the count table as it is and a running number, so every refusal of the session is in the log
-- and not only the first.
local function refused(g, st, why, warn)
    if st.refusedShown or warn == silent then return end
    st.refusedShown = true
    st.refusals = (st.refusals or 0) + 1
    warn(string.format('crafting with every base\'s storage: the window\'s counts could not be written (%s), refusal %d this session: %s',
        tostring(why), st.refusals, g.craftCacheDescribe() or 'the table is not readable'))
end

local showCounts
-- Sets the window's counts to all the bases' for every item the window counts (the station's recipes' ingredients: the
-- list judges each recipe from them too), written only when they differ, then the window re-reads them
-- (CraftingPanel:UpdateRequiredResourcesSection: the ingredients, buttons and warning; no selection change; not while the
-- craft amount box is open). False when the counts can't be read or written (said once).
showCounts = function(g, st, v, noRedraw, warn)
    if st.othersFor ~= v.w.totem or not st.othersAt or (st.tickNo or 0) - st.othersAt >= M.OTHERS_EVERY then
        st.others = g.otherTotals(v.w.pawn, v.w.totem)
        st.othersFor, st.othersAt = v.w.totem, st.tickNo or 0
    end
    local counts = M.shownCounts(v.all, g.craftCounts(v.w.pawn, v.w.totem), st.others or {})
    st.view = v
    local same = g.craftCountsMatch(counts)
    if same == nil then
        warn('crafting with every base\'s storage: the window\'s counts are not readable')
        return false
    end
    st.lastCounts = counts
    if same then return true end
    local n, missing = g.setCraftCounts(counts)
    if not n then
        refused(g, st, missing, warn)
        return false
    end
    for _, t in ipairs(missing) do warn('the crafting window has no room to count ' .. t) end -- said once
    if n > 0 and not noRedraw then g.redrawCrafting() end
    return true
end

-- Every frame while a crafting window is open (main.lua's frame loop): the game applies its own updates a moment after
-- the items change (0.4 to 0.8 s after the mod's moves, live 2026-12-03: a lent stack counted twice, one sent home as
-- gone; a craft's use counted again on top of the counts set), and the window and its list follow them. A change is
-- seen in the frame it lands, and the counts set again from the bases (the change may be real: a craft).
function M.watchTick(g, st, warn)
    local v, want = st.view, st.lastCounts
    if not (v and want) then return end
    if g.craftCountsMatch(want) ~= false then return end -- true: as set; nil: not readable (the tick says why)
    showCounts(g, st, v, g.craftAmountDialogOpen(), warn or silent)
end

-- Just before the game draws a newly selected recipe (main.lua's pre-hook on CraftingPanel:OnRecipeSelected, which
-- names it): its counts written first, so its first frame already shows every base.
function M.craftBefore(g, cfg, st, rec)
    if not (cfg.craft and rec) or rec.recipe == 'None' or rec.recipe == '' then return end
    local w = g.craftWindow()
    if not w then return end
    local r = g.recipe(rec.recipe, rec.quality)
    if not (r and r.outcome) then return end
    local v = viewOf(g, w, rec, r)
    if v then showCounts(g, st, v, true, silent) end -- no redraw: the game draws it next
end

-- Right after the game has drawn a newly selected recipe (main.lua's post-hook on CraftingPanel:OnRecipeSelected): its
-- counts set again in the same frame if anything still differs, and the window re-reads them.
function M.craftNow(g, cfg, st, log, warn)
    if not cfg.craft then return end
    local v = craftView(g, st)
    if not v then return end
    local dialog = g.craftAmountDialogOpen()
    showCounts(g, st, v, true, warn)
    if not dialog then g.redrawCrafting() end
end

-- Every tick: loans home when no window of their base is open (closed, another base's, crafting switched off); and
-- while a station's window is open, its counts set to all the bases', and the shown recipe's materials lent once it
-- stays shown (or the craft amount box opens over it). Loans stay while the window stays open: switching between
-- recipes that use the same items moves nothing.
function M.craftTick(g, cfg, st, log, warn, now)
    st.loans = st.loans or {}
    local v = cfg.craft and craftView(g, st) or nil
    if st.pending and #st.pending > 0 and not v and not g.craftWindow() then sendPendingHome(g, st, log) end
    if #st.loans > 0 then returnLoans(g, st, log, v and v.w.totem) end
    if not v then
        st.shownKey, st.view, st.lentFor, st.refusedShown = nil, nil, nil, nil
        return
    end
    if st.shownKey ~= v.key then st.shownKey, st.shownAt = v.key, st.tickNo or 0 end
    local dialog = g.craftAmountDialogOpen()
    if not showCounts(g, st, v, dialog, warn) then return end
    if st.lentFor ~= v.key and (dialog or (st.tickNo or 0) - st.shownAt >= M.LEND_AFTER) then
        lendFor(g, cfg, st, v, log, warn)
        if not st.othersAt then showCounts(g, st, v, dialog, warn) end -- stacks moved: the counts again at once
    end
end

-- A button clicked in the open window (main.lua's hooks, before the game acts): the materials lent at once, without
-- waiting for LEND_AFTER (keys don't come here; the lending ahead covers them).
function M.order(g, cfg, st, log, warn, now)
    if not cfg.craft then return end
    st.loans = st.loans or {}
    local v = craftView(g, st)
    if not v or st.lentFor == v.key then return end
    lendFor(g, cfg, st, v, log, warn)
end

M.STACKS_PER_TICK = 3 -- stacks brought per tick at most: a split and a join each, a third join when one is undone (more
                      -- than 10 player actions in a frame gets the player kicked; the moves themselves are no actions)
M.RETRY_S = 30        -- an item the other bases lack, or that could not be brought, waits this long
M.TELL_S = 300        -- the same shortage or failure is told on screen at most this often (always logged)

function M.newState() return { wait = {}, told = {}, loans = {} } end

local function tell(st, key, now)
    if st.told[key] and now - st.told[key] < M.TELL_S then return false end
    st.told[key] = now
    return true
end

local function labelOf(storages, backpack, inv)
    if not inv then return 'this base' end
    if backpack and inv:GetAddress() == backpack:GetAddress() then return 'your backpack' end
    for _, s in ipairs(storages) do if s.inv:GetAddress() == inv:GetAddress() then return s.label end end
    return 'this base'
end

-- What the player builds that the supply serves, if anything: { t = { pc, pawn, totem }, name (what it is for),
-- wants = { template = amount }, storages() (this base's storages that count: where brought stacks go), refresh() }:
-- the piece picked, inside a base's land (the game's build from storage).
local function buildJob(g, cfg)
    local t = g.buildTarget()
    if not t then return nil end
    local piece = g.piece(t.row)
    if not piece then return nil end
    local cost = M.cost(piece.base, g.costMultiplier())
    return { t = t, name = piece.name, wants = M.wants(cost, g.counts(t.pawn, t.inventories), M.pieces(t.mode, cfg.stock)),
        storages = function() return g.buildStorages(t.pawn, t.totem, t.inventories) end,
        refresh = function() g.refreshBuildCounts(t) end }
end

-- One look at what the player builds: when the picked piece's materials run low in the base it is built in (as the game
-- counts them: the player's inventories and that base's storage), they are brought from the player's other bases'
-- chests and storage containers into this base's storage, a few stacks a tick. g: the game side (Scripts/game.lua;
-- tests pass a fake), cfg: { build (switch), stock, logMoves }, st: M.newState(), log(text), warn(text) (said once per
-- text), now: os.time(). Returns the message shown, if any.
function M.tick(g, cfg, st, log, warn, now)
    st.tickNo = (st.tickNo or 0) + 1
    local job = cfg.build ~= false and buildJob(g, cfg) or nil
    if not job then return end
    local t, wants = job.t, job.wants
    local list = {}
    for template, amount in pairs(wants) do
        local until_ = st.wait[t.totem .. '|' .. template]
        if not until_ or now >= until_ then list[#list + 1] = { template = template, amount = amount } end
    end
    if #list == 0 then return end
    table.sort(list, function(a, b) return a.template < b.template end)
    local bases = g.otherBases(t.pawn, t.totem)
    if #bases == 0 then -- a single base: nothing to bring from (looked at again later: one may be built)
        for _, w in ipairs(list) do st.wait[t.totem .. '|' .. w.template] = now + M.RETRY_S end
        return
    end
    for _, b in ipairs(bases) do b.label = M.baseLabel(b.name, b.distance) end
    local ctx, why = g.context(t.pc, t.pawn)
    if not (ctx and ctx.stagingEntry and ctx.stagingEntry.dedicated) then
        -- never through the backpack: putting back what a refused step leaves (game.rescue) would empty it
        return warn('bringing from other bases is off: ' .. (why or 'your trading inventory was not found'))
    end
    local ops = g.opsFor(ctx)
    local storages = job.storages()
    local backpack = g.backpack(t.pawn)
    local brought, byKey, short, failed, budget = {}, {}, {}, {}, M.STACKS_PER_TICK
    for _, w in ipairs(list) do
        if budget <= 0 then break end
        local key = t.totem .. '|' .. w.template
        local name = g.itemName(w.template)
        local picks, found = M.pick(bases, w.template, w.amount)
        for _, p in ipairs(picks) do
            if budget <= 0 then break end
            budget = budget - 1
            g.catalogEntry(t.pawn, w.template, p.id) -- its stack limit, for merging onto this base's stack
            local dests, homes = {}, {}
            for _, s in ipairs(storages) do s.items = g.items(t.pawn, s.inv) or s.items end -- as they are now
            for i, s in ipairs(M.destinations(storages, w.template)) do dests[i] = s.inv end
            -- where the rest of the stack goes when its own storage won't take it back: the source base's others
            for _, s in ipairs(M.destinations(p.base.storages, w.template)) do
                if s ~= p.storage then homes[#homes + 1] = s.inv end
            end
            local r = g.bring(ops, { id = p.id, template = w.template, count = p.stack }, p.count, p.storage.inv, dests,
                backpack, homes)
            if r.got > 0 then
                local k = p.base.label .. '|' .. w.template
                if byKey[k] then
                    byKey[k].count = byKey[k].count + r.got
                else
                    byKey[k] = { from = p.base.label, name = name, count = r.got }
                    brought[#brought + 1] = byKey[k]
                end
                if cfg.logMoves then
                    log(string.format('brought: %d %s from %s (%s) to %s, for the %s', r.got, name, p.base.label,
                        p.storage.label, labelOf(storages, backpack, r.to), job.name))
                end
            end
            if r.got == 0 or (r.stuck or 0) > 0 then
                local reason = (r.stuck or 0) > 0
                    and string.format('%d stack(s) wait in your trading inventory; a Storage Sorter puts them away', r.stuck)
                    or tostring(r.why)
                log(string.format('FAILED to bring %d %s from %s (%s): %s', p.count, name, p.base.label, p.storage.label,
                    reason))
                st.wait[key] = now + M.RETRY_S
                if tell(st, 'failed|' .. key, now) then
                    if not failed[reason] then
                        failed[reason] = {}
                        failed[#failed + 1] = reason
                    end
                    failed[reason][#failed[reason] + 1] = name
                end
                break
            end
        end
        if found < w.amount then
            st.wait[key] = now + M.RETRY_S
            if tell(st, 'short|' .. key, now) then short[#short + 1] = name end
            log(string.format('your other bases have %d %s of the %d wanted, for the %s', found, name, w.amount, job.name))
        end
    end
    if #brought > 0 then job.refresh() end
    if #brought == 0 and #short == 0 and #failed == 0 then return end
    local text = M.message(job.name, brought, short)
    for _, reason in ipairs(failed) do -- one line per reason: "Could not bring Silicone Block, Spice Melange: ..."
        text = text .. (text ~= '' and '\n' or '') .. 'Could not bring ' .. table.concat(failed[reason], ', ') .. ': ' .. reason
    end
    if not g.showMessage(text) then log(text) end
    return text
end

return M
