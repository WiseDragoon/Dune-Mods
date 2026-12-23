-- Storage Sorter: the Blacklist and Trash chests (the user, 2026-12-13). Pure Lua (tests/lists_test.lua).
--
-- A chest named just Blacklist is a list of items the sorter never moves out of any chest of the network, a Dump included:
-- every item KIND found inside it (its template: Healkit and Healkit Mk2 are two) is blacklisted. A chest named just Trash or
-- Trashlist is a list of items to throw away: the kinds inside it are sent to a Trash Bin wherever else the network holds
-- them. Several chests of one kind are joined, whichever base they are in. A kind in both lists is blacklisted (nothing is
-- destroyed on a doubt).
--
-- The items in a list chest are only markers: the sorter never moves, merges, sorts or counts a list chest as a destination (the
-- reader drops it), and the game's crafting and building cannot use them up (main.lua parks the ones they could in the player's
-- bank while they run). While some are parked they still count: rules() takes them as the chests' own.
--
-- A stack of a listed kind found in a chest or Dump (kind 'storage' in plan.lua's records) is marked `it.list` = 'black' or 'trash':
-- plan.lua leaves a marked stack where it is (it still takes room), feed.lua sends the 'trash' ones to the bin. Stacks in machine
-- outputs (a refinery's, a vehicle's cargo, the backpack) are never marked: they are emptied as always.
local DIR = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/[^/]+$') or '.'
local plan = dofile(DIR .. '/plan.lua')
local L = {}

L.BLACK, L.TRASH = 'black', 'trash'

-- What a chest's name makes it: 'black' (the one word Blacklist), 'trash' (the one word Trash or Trashlist), or nil. Any case. The names
-- of the game's other languages come here in English already (languages.lua's special).
function L.kind(name)
    local w = plan.words(name)
    if #w ~= 1 then return nil end
    if w[1] == 'blacklist' then return L.BLACK end
    if w[1] == 'trash' or w[1] == 'trashlist' then return L.TRASH end
    return nil
end

function L.empty() return { black = {}, trash = {}, both = {} } end

-- The joined lists. chests: { { list = 'black' | 'trash', items = { { template } } } }, the list chests of every base the player
-- may use (each with its `key`); parked (optional): { { list, template, from (the key of the chest it came from) } }, markers set aside
-- from the chests for a while (main.lua). Returns
-- { black = { [template] = true }, trash = { [template] = true }, both = { [template] = true } (in both: black wins, and
-- it is not in trash) }.
function L.rules(chests, parked)
    local r = L.empty()
    local function add(list, template)
        if template == nil then return end
        if list == L.BLACK then r.black[template] = true elseif list == L.TRASH then r.trash[template] = true end
    end
    for _, c in ipairs(chests or {}) do
        for _, it in ipairs(c.items or {}) do add(c.list, it.template) end
    end
    -- A parked marker counts while the chest it came from is still a chest of its kind: with that chest dismantled or renamed (or the
    -- marker taken out of the bank by hand: main.lua's engine forgets it then), its kind leaves the list at once.
    local alive = {}
    for _, c in ipairs(chests or {}) do
        if c.key ~= nil then alive[c.key .. ' ' .. tostring(c.list)] = true end
    end
    for _, p in ipairs(parked or {}) do
        if p.from == nil or alive[p.from .. ' ' .. tostring(p.list)] then add(p.list, p.template) end
    end
    for template in pairs(r.trash) do
        if r.black[template] then
            r.trash[template] = nil
            r.both[template] = true
        end
    end
    return r
end

local function count(set)
    local n = 0
    for _ in pairs(set) do n = n + 1 end
    return n
end

function L.hasAny(rules) return rules ~= nil and (next(rules.black) ~= nil or next(rules.trash) ~= nil) end

-- "blacklist: 2 kinds, trash: 1 kind" (a line for the log, so a change of the lists is seen there).
function L.summary(rules)
    local b, t = count(rules.black), count(rules.trash)
    local text = string.format('blacklist: %d kind%s, trash: %d kind%s', b, b == 1 and '' or 's', t, t == 1 and '' or 's')
    local both = count(rules.both)
    if both > 0 then text = text .. string.format(' (%d in both: kept)', both) end
    return text
end

-- What changed between two sets of rules, for the log: "blacklist +Healkit +Light Dart -Iron; trash +Dart" (at most six names each, then
-- "and 3 more"), or nil when nothing did. `name(template)` gives an item's name for the text (default: the template). The second value
-- is whether any kind left a list.
function L.diff(old, new, name)
    local parts, removedAny = {}, false
    local function names(set)
        local out = {}
        for template in pairs(set) do out[#out + 1] = name and name(template) or template end
        table.sort(out)
        return out
    end
    local function show(set, sign, bits)
        local list = names(set)
        for i = 1, math.min(#list, 6) do bits[#bits + 1] = sign .. list[i] end
        if #list > 6 then bits[#bits + 1] = string.format('and %d more %s', #list - 6, sign == '+' and 'added' or 'removed') end
    end
    for _, list in ipairs({ L.BLACK, L.TRASH }) do
        local added, removed = {}, {}
        for template in pairs(new[list]) do if not old[list][template] then added[template] = true end end
        for template in pairs(old[list]) do if not new[list][template] then removed[template] = true end end
        local bits = {}
        show(added, '+', bits)
        show(removed, '-', bits)
        if next(removed) then removedAny = true end
        if #bits > 0 then parts[#parts + 1] = (list == L.BLACK and 'blacklist ' or 'trash ') .. table.concat(bits, ' ') end
    end
    if #parts == 0 then return nil, false end
    return table.concat(parts, '; '), removedAny
end

-- Marks the stacks of `storages` (plan.lua's records) that the lists keep where they are: `it.list` = 'black' for a blacklisted kind,
-- 'trash' for a trash-listed one, in the records of kind 'storage' (chests and Dumps) only.
function L.mark(storages, rules)
    for _, s in ipairs(storages) do
        if s.kind == 'storage' then
            for _, it in ipairs(s.items) do
                if rules.black[it.template] then it.list = L.BLACK
                elseif rules.trash[it.template] then it.list = L.TRASH
                else it.list = nil end
            end
        end
    end
end

-- Whether any stack of the records (plan.lua's: { items = { { template } } }) is of an item of `set` ({ [template] = true }).
function L.holdsAny(storages, set)
    for _, s in ipairs(storages) do
        for _, it in ipairs(s.items) do
            if set[it.template] then return true end
        end
    end
    return false
end

-- The set of templates to send to a Trash Bin: the scrap (when `scrap` is given: feed.lua's list) and the trash list, without
-- what is blacklisted. nil when there is nothing.
function L.trashSet(rules, scrap)
    local set, any = {}, false
    for template in pairs(scrap or {}) do
        if not rules.black[template] then set[template], any = true, true end
    end
    for template in pairs(rules.trash) do set[template], any = true, true end
    return any and set or nil
end

return L
