-- Storage Sorter: its looks (pure Lua, tested by tests/looks_test.lua). E on a sorter opens a window with their pictures: the container it is
-- built as, or one of the user's characters standing there, playing a standing idle (Scripts/characters.lua; Scripts/game.lua shows it). The
-- user's list, 2026-11-28: only the characters they picked. This mod reads nothing from the Model Viewer (the user: it must not depend on it).
-- The pictures (Icons/Looks) are photographs of the real models, made with tools/look_pictures.py: the game has none (the user, 2026-12-25).
-- Each sorter's choice is kept by its position in looks.txt (a value set on a placed piece is not known to be saved by
-- the game); when the player moves a sorter, its choice goes with it (L.follow).
local L = {}
local HERE = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/[^/]+$') or '.'
L.CHARACTERS = dofile(HERE .. '/characters.lua')

-- A look's name from its path: "SK_NPC_ArenaWatcher_03" -> "Arena Watcher 03", "SK_NPC_HarkonnenQuartermaster_MorphT"
-- -> "Harkonnen Quartermaster", "SK_Atreides_Assault_BodyType_1" -> "Atreides Assault", a repeated name once, the game's short words whole.
local WORDS = { Atre = 'Atreides', Hark = 'Harkonnen', Harko = 'Harkonnen', Choam = 'CHOAM' }
function L.nameOf(path)
    local n = (path or ''):match('([^/.]+)$') or ''
    n = n:gsub('^S[KM]_', ''):gsub('^VAT_', ''):gsub('^NPC_', ''):gsub('^Outfit_', ''):gsub('_BodyType_%d+$', ''):gsub('_MorphT$', '')
        :gsub('BeneG', 'BeneGesserit'):gsub('SukD', 'SukDoctor'):gsub('(%l)([%u%d])', '%1_%2'):gsub('(%d)(%u%l)', '%1_%2')
    local w = {}
    for part in n:gmatch('[^_]+') do w[#w + 1] = WORDS[part] or part end
    local half = #w // 2
    if #w > 0 and #w % 2 == 0 then -- named NPCs repeat their name: keep it once
        local same = true
        for i = 1, half do if w[i] ~= w[i + half] then same = false break end end
        if same then for i = #w, half + 1, -1 do w[i] = nil end end
    end
    return table.concat(w, ' ')
end

-- The looks, in order: { { name, path } }: the container first (path nil), then the user's characters, each once.
function L.list()
    local looks, seen = { { name = 'Container' } }, {}
    local function add(path)
        if not seen[path] then
            seen[path] = true
            looks[#looks + 1] = { name = L.nameOf(path), path = path }
        end
    end
    for _, path in ipairs(L.CHARACTERS) do add(path) end
    return looks
end

-- The groups of the window: a heading, and what is left of a look's name under it. A look in none of them comes first, without a heading.
local GROUPS = {
    { 'Arena', '^Arena (.+)' }, { 'Atreides', 'Atreides (.+)' }, { 'Harkonnen', '^Harkonnen (.+)' },
    { 'Imperial civilians', '^Imperial Civilian (.+)' }, { 'Smugglers', '^Smuggler Civilian (.+)' }, { 'Maula slaves', '^Maula Slave (.+)' },
    { 'Native civilians', '^Native Civilian (.+)' }, { 'Visions', '^Challenge Room %d+ Vision %d+ (%a+ ?%d*)' },
}
local CONTAINER = 'SM_Env_Prop_BeneT_LootContainer_BodyParts' -- the picture of the look without a path: the sorter's own model (WiseCore/pieces.lua)

-- The looks as the window (WiseCore's shared window.lua) shows them: { { heading (or nil), items = { { id = path ('' for the container), name,
-- file = its picture in `folder` } } } }, each group in the list's order.
function L.groups(looks, folder)
    local groups = { { items = {} } }
    for i, g in ipairs(GROUPS) do groups[i + 1] = { heading = g[1], items = {} } end
    for _, look in ipairs(looks) do
        local group, name = groups[1], look.name
        for i, g in ipairs(GROUPS) do
            local rest = look.name:match(g[2])
            if rest then group, name = groups[i + 1], rest break end
        end
        group.items[#group.items + 1] = { id = look.path or '', name = name, file = folder .. '/' .. (look.path and look.path:match('([^/.]+)$') or CONTAINER) .. '.png' }
    end
    return groups
end

-- Where a look is in the list (1 for the container or an unknown one).
function L.position(looks, path)
    for i, look in ipairs(looks) do if (look.path or '') == (path or '') then return i end end
    return 1
end

-- A sorter's key: its position, to the centimetre.
function L.key(x, y, z)
    return string.format('%d,%d,%d', math.floor(x + 0.5), math.floor(y + 0.5), math.floor(z + 0.5))
end

-- A sorter seen at `key`: if it stood elsewhere before, it was moved, and its look goes with it (the user, 2026-11-28:
-- moving it reset its look). The game keeps a moved piece's actor and entity, so `id` (its entity) tells it is the
-- same sorter. at: { [id] = key } where each sorter was last seen (the caller keeps it); chosen: { [key] = path }.
-- Returns true when chosen changed (to be saved).
function L.follow(chosen, at, id, key)
    local before = at[id]
    at[id] = key
    if not before or before == key then return false end
    local changed = chosen[before] ~= nil or chosen[key] ~= nil
    chosen[key], chosen[before] = chosen[before], nil
    return changed
end

-- looks.txt: one "key = path" line per sorter not showing its container.
function L.parse(text)
    local map = {}
    for line in (text or ''):gmatch('[^\r\n]+') do
        local k, v = line:match('^%s*(%-?%d+,%-?%d+,%-?%d+)%s*=%s*(%S+)%s*$')
        if k then map[k] = v end
    end
    return map
end

function L.serialize(map)
    local keys = {}
    for k, v in pairs(map) do if v and v ~= '' then keys[#keys + 1] = k end end
    table.sort(keys)
    local lines = { '; Storage Sorter looks: each sorter (by its position) and the character it shows. Written by the mod.' }
    for _, k in ipairs(keys) do lines[#lines + 1] = k .. ' = ' .. map[k] end
    return table.concat(lines, '\n') .. '\n'
end

return L
