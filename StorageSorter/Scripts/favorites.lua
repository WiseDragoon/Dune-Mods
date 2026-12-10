-- Storage Sorter: the player's favorite items (pure Lua, tested by tests/favorites_test.lua). The user, 2026-12-10: pressing a key on an
-- item in the tooltip marks it; a favorite is never put away by Quick Deposit and is not offered by the Recycler or an NPC's sell window.
--
-- An item is known by its DATABASE id (the game's own, persistent number of that stack: it stays the same when the stack moves to
-- another slot, another inventory, and across game restarts), never by its slot, and not by its entity id (those are handed out again at
-- every load). Splitting a stack gives the new part a new database id, so only the original part stays a favorite; joining two stacks
-- keeps one of the two ids (live 2026-12-10, scripts in research/snapshot_backpack_ids.lua).
-- The template (the item's name) is kept with the id and checked as well, so an id that a new world hands out again to another item
-- is not taken for a favorite.
-- favorites.txt: one "id template" line per favorite, written by the mod.
local F = {}

-- A database id from the 8 bytes the game keeps it in (little endian), as a decimal text: "50553141". Nil if it is not 8 bytes.
function F.idOf(raw)
    if type(raw) ~= 'string' or #raw ~= 8 then return nil end
    return string.format('%d', (string.unpack('<I8', raw)))
end

function F.new() return { map = {} } end

-- The list from favorites.txt's text (the lines it does not understand are left out).
function F.parse(text)
    local st = F.new()
    for line in (text or ''):gmatch('[^\r\n]+') do
        local id, template = line:match('^%s*(%d+)%s+(%S+)%s*$')
        if id then st.map[id] = template end
    end
    return st
end

function F.serialize(st)
    local ids = {}
    for id in pairs(st.map) do ids[#ids + 1] = id end
    table.sort(ids, function(a, b) return tonumber(a) < tonumber(b) end)
    local lines = { '; Storage Sorter favorites: each favorite item by its database id and its name. Written by the mod.' }
    for _, id in ipairs(ids) do lines[#lines + 1] = id .. ' ' .. st.map[id] end
    return table.concat(lines, '\n') .. '\n'
end

-- Whether the item with this database id (text) and template is a favorite.
function F.has(st, id, template)
    return id ~= nil and st.map[id] ~= nil and st.map[id] == template
end

-- Marks the item, or unmarks it when it is one. Returns whether it is a favorite now.
function F.toggle(st, id, template)
    if F.has(st, id, template) then
        st.map[id] = nil
        return false
    end
    st.map[id] = template
    return true
end

function F.count(st)
    local n = 0
    for _ in pairs(st.map) do n = n + 1 end
    return n
end

return F
