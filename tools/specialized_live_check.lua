-- Read-only check of the Storage Sorter's specialized storages (Ice and Blood) against the running game:
--   tools/bridge.sh tools/specialized_live_check.lua        (in a world, DevBridge enabled, a base with the storages built)
-- It loads the mod's own native.lua, game.lua, plan.lua and feed.lua from the repository (DIR below) and
--   1. reads the game's rules (DT_ItemTableContainerItems) and lists the storages found in each base,
--   2. checks that every stack now in a specialized storage is accepted by the rule (the evaluator against the contents),
--      and that the tags the sorter reads from the stacks give the same answers as the item tables' (the game's source),
--   3. makes a plan for each base and prints the moves it WOULD make (none is made),
--   4. lists what each rule takes, by display name, from every item table (full lists in OUT), the items taken by
--      two storages, and any scrap or machine fuel a specialized storage would take.
-- Nothing is written to the game. The item tables take a second or two to read: run it when a hitch doesn't matter.
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/'
local DIR = ROOT .. 'StorageSorter/'
local OUT = DIR .. 'research/specialized_items.txt' -- the full lists, kept in the repository (rewritten at every run)
local cache, env = {}, setmetatable({}, { __index = _G })
local function req(n)
    -- the native helper's Lua side is WiseCore's, shared by every mod (shared/native.lua); the rest is the Sorter's own
    local file = n == 'native' and ROOT .. 'shared/native.lua' or DIR .. 'Scripts/' .. n .. '.lua'
    if cache[n] == nil then cache[n] = assert(loadfile(file, 't', env))() or true end
    return cache[n]
end
env.require = req
local N, G, plan, feed = req('native'), req('game'), req('plan'), req('feed')
local function report(ok, text) print((ok and 'OK  ' or 'BAD ') .. text) end
local function try(f) local ok, v = pcall(f) if ok then return v end return nil end

local ready, why = G.init(N)
report(ready, 'game.lua initialised' .. (ready and '' or (': ' .. tostring(why))))
if not ready then return end

-- 1. The rules, and the base's storages --------------------------------------------------------------------------
local dt = StaticFindObject('/Game/Dune/Systems/Items/DT_ItemTableContainerItems.DT_ItemTableContainerItems')
local rules, rowOf = {}, {}
for row, label in pairs(G.SPECIALIZED_ROWS) do
    local rule = dt and G.readRule(dt, row)
    rules[row] = rule
    local n = 0
    for _ in pairs(rule and rule.items or {}) do n = n + 1 end
    report(rule ~= nil, string.format('rule %-30s %-20s %d templates, tags [%s]%s', row, label, n,
        rule and table.concat(rule.tags, ', ') or '', rule and rule.invert and ' INVERTED' or ''))
end

local NEW_OUTPUTS = { FastRefinery_Placeable = true, IceRefinery_Placeable = true } -- the Ice and Blood refineries (emptied)
local totems, seen = {}, {}
local anyActor
for _, a in ipairs(FindAllOf('DunePlaceableBase') or {}) do
    if valid(a) then
        local row = try(function() return a.m_BuildingType.Name:ToString() end)
        if row and (G.SPECIALIZED_ROWS[row] or NEW_OUTPUTS[row]) then
            local t = try(function() return a.m_TotemOwnerEntityId.m_Id end)
            anyActor = anyActor or a
            if t and t ~= 0 and not seen[t] then seen[t] = true totems[#totems + 1] = t end
        end
    end
end
if #totems == 0 then print('no specialized storage, Rapid Refinery or Ice Refinery is built in any base') end

local labelOf, seenInBase = {}, {} -- seenInBase: template -> the tags the sorter reads from a stack of it
for _, totem in ipairs(totems) do
    local stores, unread = G.storages(totem)
    print(string.format('-- base %s: %d storages and outputs, %d specialized left out (unread)', tostring(totem), #stores, unread))
    local list, catalog = {}, {}
    for _, s in ipairs(stores) do
        labelOf[s.id] = s.label
        if s.specialized or NEW_OUTPUTS[s.row] then
            print(string.format('   %-22s %-9s %2d slots, volume %-8s name "%s"%s', s.label, s.kind, s.slots, tostring(s.volume),
                s.name, s.specialized and (' (takes ' .. s.specialized.label .. ' items)') or ''))
        end
        local items = G.items(anyActor, s.inv)
        if items then
            local copy = {}
            for i, it in ipairs(items) do
                copy[i] = { slot = it.slot, id = it.id, template = it.template, count = it.count }
                if catalog[it.template] == nil then catalog[it.template] = G.catalogEntry(anyActor, it.template, it.id) or false end
                if catalog[it.template] then seenInBase[it.template] = catalog[it.template].tags end
            end
            list[#list + 1] = { id = s.id, kind = s.kind, name = s.name, slots = s.slots, volume = s.volume, items = copy,
                specialized = s.specialized }
            -- 2. what is in a specialized storage must be accepted by its rule
            if s.specialized then
                local bad = 0
                for _, it in ipairs(copy) do
                    local info = catalog[it.template]
                    if info and not plan.accepts(s.specialized, it.template, info) then
                        bad = bad + 1
                        print(string.format('BAD  %s holds %s (%s), tags [%s]: the rule says no', s.label, it.template,
                            info.name, table.concat(info.tags, ', ')))
                    end
                end
                report(bad == 0, string.format('%s: all %d stack(s) in it are accepted by its rule', s.label, #copy))
            end
        else
            print('   (unreadable now: ' .. s.label .. ')')
        end
    end
    for template, entry in pairs(catalog) do if entry == false then catalog[template] = nil end end

    -- 3. the plan, not run
    local moves = plan.plan(list, catalog, 500, G.itemNames(), {})
    local sums, order = {}, {}
    for _, mv in ipairs(moves) do
        local k = string.format('%s -> %s', labelOf[mv.from] or '?', labelOf[mv.to] or '?')
        local what = (catalog[mv.template] and catalog[mv.template].name) or mv.template
        local key = k .. ' | ' .. what
        if not sums[key] then sums[key] = { k = k, what = what, n = 0 } order[#order + 1] = key end
        sums[key].n = sums[key].n + mv.count
    end
    print(string.format('-- the plan for this base would make %d move(s) (not run):', #moves))
    for _, key in ipairs(order) do print(string.format('   %-60s %6d  %s', sums[key].k, sums[key].n, sums[key].what)) end
    for _, line in ipairs(plan.report(list, catalog, G.itemNames())) do print('   report: ' .. line) end
end

-- 4. what each rule takes, from every item table ---------------------------------------------------------------
local accepted, byTemplate, done, tableTags, untagged = {}, {}, {}, {}, {}
for row in pairs(G.SPECIALIZED_ROWS) do accepted[row] = {} end
for _, d in ipairs(FindAllOf('DataTable') or {}) do
    if valid(d) and try(function() return d.RowStruct:GetFName():ToString() end) == 'BaseItemTableRow' then
        d:ForEachRow(function(key, row)
            local template = type(key) == 'string' and key or try(function() return key:ToString() end)
            local name = try(function() return row.StaticData.Name:ToString() end)
            if template and name and name ~= '' and not done[template] then
                done[template] = true
                local tags = {}
                pcall(function()
                    row.StaticData.ItemTags.GameplayTags:ForEach(function(_, t) tags[#tags + 1] = t:get().TagName:ToString() end)
                end)
                local info = { tags = tags }
                tableTags[template] = tags
                local desc = try(function() return row.StaticData.ShortDesc:ToString() end) or ''
                if desc:find('^Schematic') and not plan.accepts(rules.SchematicContainer_Placeable or { items = {}, tags = {} }, template, info) then
                    local by = {}
                    for row3, rule3 in pairs(rules) do
                        if rule3 and plan.accepts(rule3, template, info) then by[#by + 1] = G.SPECIALIZED_ROWS[row3] end
                    end
                    untagged[#untagged + 1] = name .. ' (' .. template .. ')' .. (#by > 0 and (' TAKEN BY ' .. table.concat(by, '+')) or '')
                end
                for row2, rule in pairs(rules) do
                    if rule and plan.accepts(rule, template, info) then
                        accepted[row2][#accepted[row2] + 1] = { template = template, name = name }
                        byTemplate[template] = byTemplate[template] or {}
                        table.insert(byTemplate[template], G.SPECIALIZED_ROWS[row2])
                    end
                end
            end
        end)
    end
end
local checked, differ = 0, 0
for template, tags in pairs(seenInBase) do
    if tableTags[template] then
        checked = checked + 1
        for row, rule in pairs(rules) do
            if rule and plan.accepts(rule, template, { tags = tags }) ~= plan.accepts(rule, template, { tags = tableTags[template] }) then
                differ = differ + 1
                print(string.format('BAD  %s: the stack\'s tags [%s] and the item table\'s [%s] disagree for %s', template,
                    table.concat(tags, ', '), table.concat(tableTags[template], ', '), G.SPECIALIZED_ROWS[row]))
            end
        end
    end
end
report(differ == 0 and checked > 0, string.format('tags read from %d stacks give the same answers as the item tables\' (%d differences)', checked, differ))
local f = io.open(OUT, 'wb') -- binary: lines end with LF, not the CRLF a text file gets under Wine
if f then
    f:write(string.format('# What each specialized storage takes, read from the game\'s DT_ItemTableContainerItems on %s.\n', os.date('%Y-%m-%d')))
    f:write('# One line per item: its template, a tab, its name in the game. Made by tools/specialized_live_check.lua.\n')
end
for row, label in pairs(G.SPECIALIZED_ROWS) do
    local list = accepted[row]
    table.sort(list, function(a, b) return a.name < b.name end)
    local names = {}
    for _, x in ipairs(list) do names[#names + 1] = x.name end
    print(string.format('== %s (%s): %d items%s', label, row, #list, #list > 40 and ' (first 40; all in ' .. OUT .. ')' or ''))
    print('   ' .. table.concat(names, ', ', 1, math.min(#names, 40)))
    if f then
        f:write(string.format('== %s (%s): %d items\n', label, row, #list))
        for _, x in ipairs(list) do f:write(string.format('%s\t%s\n', x.template, x.name)) end
    end
end
if f then f:close() end
table.sort(untagged)
local live = {} -- the game's own legacy rows start with D_ (D_KindjalSchematic, D_T5_Armor...): not told apart here, but listed last
for _, u in ipairs(untagged) do if not u:find('%(D_') then live[#live + 1] = u end end
print(string.format('== described as a schematic but without a schematic tag (the Archive does not take them): %d, %d not named D_...%s',
    #untagged, #live, #live > 0 and (': ' .. table.concat(live, '; ', 1, math.min(#live, 40))) or ''))
local shared = {}
for template, labels in pairs(byTemplate) do if #labels > 1 then shared[#shared + 1] = template .. ' (' .. table.concat(labels, ' + ') .. ')' end end
table.sort(shared)
print('== taken by two storages: ' .. (#shared == 0 and 'none' or table.concat(shared, '; ')))
local hits = {}
for template in pairs(feed.SCRAP) do if byTemplate[template] then hits[#hits + 1] = 'scrap ' .. template .. ' -> ' .. table.concat(byTemplate[template], '+') end end
for row, m in pairs(feed.MACHINES) do
    for _, fuel in ipairs(m.fuels) do if byTemplate[fuel] then hits[#hits + 1] = m.label .. ' fuel ' .. fuel .. ' -> ' .. table.concat(byTemplate[fuel], '+') end end
end
if byTemplate[feed.CORPSE] then hits[#hits + 1] = 'corpse -> ' .. table.concat(byTemplate[feed.CORPSE], '+') end
table.sort(hits)
print('== scrap, fuels and corpses a specialized storage would take: ' .. (#hits == 0 and 'none' or table.concat(hits, '; ')))
