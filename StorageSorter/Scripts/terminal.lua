-- Storage Sorter: the Storage Terminal, every base's storage in one window (the user, 2026-12-03: "can't we have all
-- the storages consolidated? having to switch between storages then open is a hassle, besides with the storage sorter
-- moving the items I have no idea where some of the items end up being"). Rules and steps; the game side is passed in
-- (Scripts/game.lua, or a fake in tests/terminal_test.lua).
--
-- The game's storage window shows one inventory, so the terminal (a WiseCore piece with 600 slots) gathers every stack
-- of every storage of every base the player may use into itself while its window is open, in the order of the items'
-- names, and sends each stack back where it came from once the window is closed: its own storage, else another storage
-- of its base (a storage can be fuller than the game lets anything back in: MODDING-NOTES, "First live transfer").
-- What the player puts in goes into the terminal's own base's storage. What fits nowhere stays in the terminal.
--
-- The window has a search box (the user, 2026-12-06): with something typed, only the stacks whose item name has every
-- typed word in it are gathered. A new search first sends everything gathered home, then gathers the matches into the
-- empty terminal, so they fill it from its first slot in the order of the names (the grid keeps every stack in its
-- slot: taking some out would leave holes between the matches).
--
-- Every gathered stack is recorded before it moves, by what lasts across loads: its database id, the storage it came
-- from (that inventory's entity id), its base, and the terminal holding it. The records are saved in terminal.txt, so
-- a crash or a reload while the window is open still sends everything home (the next time the terminal is seen closed).
local DIR = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/[^/]+$') or '.'
local lower = dofile(DIR .. '/text.lua').lower
local T = {}

T.MOVES_PER_TICK = 50 -- stacks moved per tick at most (a tick is 100 ms; a move with its check takes well under 1 ms)
T.STUCK_RETRY_S = 60  -- a stack that fit nowhere is tried again after this long (or when the window opens and closes)
T.SETTLE_TICKS = 4    -- a typed search must stay the same this many ticks before the terminal follows it (not every key)
T.REFOCUS_TICKS = 3   -- after a search has moved its stacks, the search box gets the keyboard back for this many quiet ticks

function T.newState()
    return { records = {}, gather = nil, stuck = {}, next = {}, told = {}, saved = '' }
end

-- ---- records (terminal.txt): one stack a line: database id, terminal, origin inventory, origin base ---------------------
function T.serialize(records)
    local keys = {}
    for db in pairs(records) do keys[#keys + 1] = db end
    table.sort(keys)
    local lines = {}
    for _, db in ipairs(keys) do
        local r = records[db]
        lines[#lines + 1] = string.format('%s %s %s %s', db, r.terminal, r.origin, tostring(r.base))
    end
    return table.concat(lines, '\n') .. (#lines > 0 and '\n' or '')
end

function T.parse(text)
    local records = {}
    for line in (text or ''):gmatch('[^\n]+') do
        local db, terminal, origin, base = line:match('^(%x+) (%x+) (%x+) (%S+)$')
        if db then records[db] = { terminal = terminal, origin = origin, base = tonumber(base) or base } end
    end
    return records
end

-- ---- the search ---------------------------------------------------------------------------------------------------------
-- What is typed as its words: lower case, split at spaces ({} for none).
function T.words(text)
    local list = {}
    for w in lower(tostring(text or '')):gmatch('%S+') do list[#list + 1] = w end
    return list
end

-- What is typed as the search itself: its words with single spaces ('' for none).
function T.query(text)
    return table.concat(T.words(text), ' ')
end

-- Whether every word is part of an item's name (no words: every name).
function T.matches(name, words)
    local text = lower(tostring(name or ''))
    for _, w in ipairs(words) do
        if not text:find(w, 1, true) then return false end
    end
    return true
end

-- ---- order and places -------------------------------------------------------------------------------------------------
-- Every stack to gather, in the order the window shows them: by item name, then the biggest first. storages: { { key
-- (its inventory's entity id), base (its base's console entity id), inv, items = { { id, template, count } } } }. Only
-- the names that match the search's words (all of them if there are none).
function T.gatherOrder(storages, nameOf, words)
    local list = {}
    for _, s in ipairs(storages) do
        for _, it in ipairs(s.items or {}) do
            local name = nameOf(it.template)
            if T.matches(name, words or {}) then list[#list + 1] = { storage = s, item = it, name = name } end
        end
    end
    table.sort(list, function(a, b)
        if a.name ~= b.name then return a.name < b.name end
        if a.item.count ~= b.item.count then return a.item.count > b.item.count end
        return tostring(a.item.id) < tostring(b.item.id)
    end)
    return list
end

-- Where a stack of the terminal goes: a recorded one to its own storage first, then the other storages of its base;
-- one the player put in to the terminal's own base; storages holding that item first, then those with the most free
-- slots (full ones left out, and specialized ones, which take only some items, unless they hold the item; and the player's own,
-- `own`: a chest named for nothing in the game is never picked, but a stack's own origin is, whatever it is called). byKey:
-- storage key -> storage; byBase: base -> { storages }.
function T.homes(template, record, byKey, byBase, hereBase)
    local list, seen = {}, {}
    local function add(s)
        if s and not seen[s.key] then
            seen[s.key] = true
            list[#list + 1] = s
        end
    end
    local base = hereBase
    if record then
        add(byKey[record.origin])
        base = record.base
    end
    local ranked = {}
    for _, s in ipairs(byBase[base] or {}) do
        local held, used = 0, 0
        for _, it in ipairs(s.items or {}) do
            used = used + 1
            if it.template == template then held = held + it.count end
        end
        local free = math.max(0, (s.slots or 0) - used)
        if not s.own and (held > 0 or (free > 0 and not s.specialized)) then ranked[#ranked + 1] = { s = s, held = held, free = free } end
    end
    table.sort(ranked, function(a, b)
        if a.held ~= b.held then return a.held > b.held end
        if a.free ~= b.free then return a.free > b.free end
        return tostring(a.s.key) < tostring(b.s.key)
    end)
    for _, r in ipairs(ranked) do add(r.s) end
    return list
end

-- The terminal's title line.
function T.status(st, term, now)
    local g = st.gather
    if g and g.terminal == term.key then
        if not g.list then return string.format('Putting things back: %d stacks left', term.returning or 0) end
        if g.i <= #g.list and not g.full then return string.format('Gathering: %d of %d stacks', g.i - 1, #g.list) end
        local text
        if g.query ~= '' then
            text = string.format('Search "%s": %d stack%s', g.query, g.moved, g.moved == 1 and '' or 's')
        else
            text = string.format('Every base: %d stacks from %d storages in %d base%s', g.moved, g.storages, g.bases,
                g.bases == 1 and '' or 's')
        end
        if g.full then text = text .. string.format(' (full: %d more not shown)', #g.list - g.i + 1) end
        return text
    end
    if (term.returning or 0) > 0 then return string.format('Putting things back: %d stacks left', term.returning) end
    if (term.stuck or 0) > 0 then
        return string.format('%d stack%s stayed here: no room in %s base', term.stuck, term.stuck == 1 and '' or 's',
            term.stuck == 1 and 'its' or 'their')
    end
    return 'Every base\'s storage: open it to see it all'
end

-- The prompt's title: its name (the one given in Manage, else "Storage Terminal"), then its status.
function T.title(st, term, now)
    local status = T.status(st, term, now)
    return term.label and (term.label .. '\n' .. status) or status
end

-- ---- one tick ---------------------------------------------------------------------------------------------------------
-- g: the game side: player(), terminals() (known terminals: { key (its inventory's entity id), actor, inv, base, open }),
--   everyStorage(pawn) (every storage of every base the player may use: { key, base, inv, label, slots, items }),
--   items(pawn, inv), itemDb(pawn, id), context(pc, pawn), move(ctx, id, inv), itemName(template),
--   setHeader(actor, text), showMessage(text), query(terminal) (what is typed in its window's search box; nil when
--   there is no box to read just now, and then a second value: why the window got none), searchHasFocus(terminal) (the
--   user is typing in the box), searchFocus(terminal) (gives it the keyboard back if it lost it: true if it had to).
-- io: { save(text) } (terminal.txt). log(text). now: os.time(). Returns nothing.
function T.step(g, st, io, log, now)
    local pc, pawn = g.player()
    if not pawn then return end
    local terms = g.terminals()
    if #terms == 0 then return end
    local open
    for _, t in ipairs(terms) do if t.open then open = t break end end
    local ctx
    local function context()
        ctx = ctx or g.context(pc, pawn)
        return ctx
    end
    local function save()
        local text = T.serialize(st.records)
        if text ~= st.saved and io.save(text) then st.saved = text end
    end
    local budget = T.MOVES_PER_TICK
    local byKey, byBase
    local function places()
        if byKey then return end
        byKey, byBase = {}, {}
        for _, s in ipairs(g.everyStorage(pawn)) do
            byKey[s.key] = s
            byBase[s.base] = byBase[s.base] or {}
            table.insert(byBase[s.base], s)
        end
    end

    -- Sends a terminal's stacks home, as many as this tick's moves allow: all of them, or only the recorded ones (what
    -- it gathered: the player's own stay). Sets term.returning (still on their way) and term.stuck (fit nowhere, set
    -- aside). seenDb collects the database ids found there. False if the terminal can't be read.
    local function sendHome(term, onlyRecorded, seenDb)
        local items = g.items(pawn, term.inv)
        if not items then return false end
        term.returning, term.stuck = 0, 0
        local list = {}
        for i, it in ipairs(items) do list[i] = it end -- a copy: the moves change the cached list
        for _, it in ipairs(list) do
            local db = g.itemDb(pawn, it.id)
            if db and seenDb then seenDb[db] = true end
            local rec = db and st.records[db]
            if onlyRecorded and not rec then
                -- the player's own stack: it stays while the window is open
            elseif db and st.stuck[db] and now - st.stuck[db] < T.STUCK_RETRY_S then
                term.stuck = term.stuck + 1 -- fit nowhere a moment ago: not tried again yet
            elseif budget <= 0 then
                term.returning = term.returning + 1
            else
                -- its places in turn, from where the last tick stopped (st.next): one that fits nowhere can never
                -- hold up the others (0.8.0's first build tried the same stack's 53 places every tick)
                places()
                local c = context()
                local homes = c and T.homes(it.template, rec, byKey, byBase, term.base) or {}
                local k = (db and st.next[db]) or 1
                local done, placed = false, nil
                while c and k <= #homes and budget > 0 do
                    local s = homes[k]
                    k = k + 1
                    if not g.fits or g.fits(pawn, s, it) then
                        budget = budget - 1
                        if g.move(c, it.id, s.inv) then
                            done, placed = true, s
                            break
                        end
                    end
                end
                if done then
                    if db then st.records[db], st.next[db] = nil, nil end
                    -- said when it did not go back where it came from: it is the only place the terminal picks a storage by room
                    if not (rec and rec.origin == placed.key) then
                        log(string.format('Storage Terminal: %d %s went into %s%s', it.count, g.itemName(it.template),
                            placed.label or tostring(placed.key), rec and ' (its own storage would not take it)' or ' (put in the terminal)'))
                    end
                elseif c and k > #homes then
                    if db then st.stuck[db], st.next[db] = now, nil end
                    term.stuck = term.stuck + 1
                    log(string.format('Storage Terminal: %d %s fit nowhere in %s; it stays in the terminal',
                        it.count, g.itemName(it.template), rec and 'its base' or 'this base'))
                else
                    if db then st.next[db] = k end
                    term.returning = term.returning + 1 -- the next tick goes on from there
                end
            end
        end
        return true
    end

    if open then
        -- ---- open: gather what the search asks for into it (a plan made once per opening and per search) ----
        local gat = st.gather
        if not gat or gat.terminal ~= open.key then
            gat = { terminal = open.key, settle = 0 }
            st.gather = gat
            st.stuck, st.next = {}, {} -- opening and closing again tries every stuck stack again
        end
        -- the search box: what is typed counts once it has stayed the same for a moment (not at every key). No box to
        -- read just now (the window is still opening, or its tab is hidden): the search stays as it is.
        local typed, why
        if g.query then typed, why = g.query(open) end
        if why and not gat.told then
            gat.told = true
            log('Storage Terminal: no search box in its window: ' .. why)
        end
        if typed ~= nil then typed = T.query(typed) else typed = gat.typed or '' end
        if gat.query == nil then
            gat.query, gat.typed = typed, typed -- what is typed as the window opens counts at once
        elseif typed ~= gat.typed then
            gat.typed, gat.settle = typed, 0
        else
            gat.settle = gat.settle + 1
        end
        if typed ~= gat.query and gat.settle >= T.SETTLE_TICKS then
            gat.query, gat.list = typed, nil -- a new search: a new plan, once the terminal is emptied
            -- the user is typing in the box: the list changing under it may take the keyboard from it (given back below)
            gat.refocus = g.searchHasFocus and g.searchHasFocus(open) and T.REFOCUS_TICKS or nil
        end
        local c = context()
        local gathered = 0 -- stacks this tick's batch moved in
        if c then
            if not gat.list and sendHome(open, true) and open.returning == 0 then
                local storages = g.everyStorage(pawn)
                local bases, n = {}, 0
                for _, s in ipairs(storages) do if not bases[s.base] then bases[s.base] = true n = n + 1 end end
                gat.list = T.gatherOrder(storages, g.itemName, T.words(gat.query))
                gat.i, gat.moved, gat.full, gat.storages, gat.bases = 1, 0, false, #storages, n
            end
            if gat.list then
                -- record the batch first (write-ahead), then move it
                local batch = {}
                while gat.i <= #gat.list and #batch < budget and not gat.full do
                    local e = gat.list[gat.i]
                    local db = g.itemDb(pawn, e.item.id)
                    if db then
                        st.records[db] = { terminal = open.key, origin = e.storage.key, base = e.storage.base }
                        batch[#batch + 1] = { e = e, db = db }
                    end
                    gat.i = gat.i + 1
                end
                if #batch > 0 then save() end
                gathered = #batch
                for k, b in ipairs(batch) do
                    if g.move(c, b.e.item.id, open.inv) then
                        gat.moved = gat.moved + 1
                    else
                        st.records[b.db] = nil -- still where it was
                        if #(g.items(pawn, open.inv) or {}) >= (open.slots or math.huge) then
                            gat.full = true -- the terminal is full: the rest stays where it is
                            gat.i = gat.i - (#batch - k + 1) -- back to this stack: the first not moved
                            for j = k + 1, #batch do st.records[batch[j].db] = nil end
                            break
                        end
                    end
                end
                if #batch > 0 then save() end
            end
        end
        -- the search has moved its stacks and a quiet tick follows: the grid has taken the change, so if it took the
        -- keyboard from the box too, the box gets it back (once the user clicked elsewhere, it is left alone)
        if gat.refocus and gat.list and (gat.i > #gat.list or gat.full) and gathered == 0 and budget == T.MOVES_PER_TICK then
            gat.refocus = gat.refocus > 1 and gat.refocus - 1 or nil
            if g.searchFocus and g.searchFocus(open) then
                log('Storage Terminal: the search box had lost the keyboard when the list changed: given back')
            end
        end
        g.setHeader(open.actor, T.title(st, open, now))
        return
    end

    -- ---- every window closed: send everything home ----
    st.gather = nil
    local seenDb, read = {}, {}
    for _, term in ipairs(terms) do
        if sendHome(term, false, seenDb) then
            read[term.key] = true
            if term.stuck > 0 and term.returning == 0 and not st.told[term.key] then
                st.told[term.key] = true
                g.showMessage(string.format('Storage Terminal: %d stack%s stayed in it: no room in %s base',
                    term.stuck, term.stuck == 1 and '' or 's', term.stuck == 1 and 'its' or 'their'))
            elseif term.stuck == 0 then
                st.told[term.key] = nil
            end
            g.setHeader(term.actor, T.title(st, term, now))
        end
    end
    -- a record whose terminal was read and no longer holds it: the player took it (or it never moved). Records of a
    -- terminal not read (not loaded yet after a load) stay.
    for db, r in pairs(st.records) do
        if read[r.terminal] and not seenDb[db] then st.records[db] = nil end
    end
    save()
end

return T
