-- How well chest names work in a language of the game: every item's own name, given to a chest, must take what the same item's English
-- name takes. Reads extract.py's output; run from the repository root, once for each language:
--   lua5.4 StorageSorter/research/languages/check.lua <extract.py's output folder> ru
-- A few differences are the translations' own: two items with one name, a grade left out of a name.
local folder, code = arg[1], arg[2]
local plan = dofile('StorageSorter/Scripts/plan.lua')

-- the names as game.lua's G.itemNames gives them, and a catalog of every row
local function build(lang)
    local list, seen, schematic, byId, real, quest, usual, catalog = {}, {}, {}, {}, {}, {}, {}, {}
    for _, row in ipairs(dofile(folder .. '/' .. lang .. '.lua')) do
        local id, name, description, tags = table.unpack(row)
        if not seen[name] then seen[name] = true list[#list + 1] = name end
        local isSchematic, isQuest = description:find('^Schematic') ~= nil, false
        for _, tag in ipairs(tags) do
            isSchematic = isSchematic or tag:find('^Items%.Schematics') ~= nil
            isQuest = isQuest or plan.namesNothing(tag)
        end
        if isSchematic then schematic[name] = true elseif plan.isSchematicId(id) then byId[name] = true else real[name] = true end
        if isQuest then quest[name] = true else usual[name] = true end
        catalog[id] = { name = name, tags = tags, stack = 1, size = 1, quest = isQuest }
    end
    local said = plan.languageOf(list).english and real or schematic
    for name in pairs(byId) do said[name] = true end
    for name in pairs(real) do schematic[name] = nil end
    for name in pairs(usual) do quest[name] = nil end
    list.schematic, list.quest = schematic, quest
    return plan.context(catalog, list), catalog
end

local english, items = build('en')
local lang, theirs = build(code)
-- what a player can hold: no placeholder, no quest item, no schematic, not kept out of the game
local ids = {}
for id, info in pairs(items) do
    local ok = theirs[id] and not info.quest and not plan.isJunkName(info.name) and not plan.isSchematicId(id)
    for _, tag in ipairs(info.tags) do ok = ok and tag ~= 'Items.ExcludeFromLootSystem' and not tag:find('^Items%.Schematics') end
    if ok then ids[#ids + 1] = id end
end
table.sort(ids)

local done, same, other = {}, 0, 0
for _, id in ipairs(ids) do
    local name, local_ = items[id].name, theirs[id].name
    if not done[name] then
        done[name] = true
        local first
        for _, v in ipairs(ids) do
            local e = plan.rank({ name = name }, items[v], 0, english)[1] >= 5
            local l = plan.rank({ name = local_ }, theirs[v], 0, lang)[1] >= 5
            if e ~= l then first = first or string.format('%s %s [%s]', e and 'misses' or 'also takes', theirs[v].name, items[v].name) end
        end
        if first then other = other + 1 print(string.format('   %s [%s] %s', local_, name, first)) else same = same + 1 end
    end
end
print(string.format('%s: %d item names take what they take in English, %d differ', code, same, other))
