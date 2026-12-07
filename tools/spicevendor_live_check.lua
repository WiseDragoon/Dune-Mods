-- Read-only check of the installed SpiceVendor against the running game's data, for after a game or mod update:
--   tools/bridge.sh tools/spicevendor_live_check.lua        (in a world, DevBridge enabled)
-- It runs the mod's own quality_items.lua (as installed) and reads DT_VendorTable, CDT_BaseItems and
-- DT_ItemsCraftingRecipes. Nothing is written. Each line starts with OK or BAD; see MODDING-NOTES, "SpiceVendor".
-- It holds the game thread for about 2.5 s (the recipe table), so run it when a hitch doesn't matter.
local DIR = 'Z:/home/wisedragoon/Downloads/Mods/Dune/Dune Launcher/Mods/SpiceVendor/'
local cache, env = {}, setmetatable({}, { __index = _G })
local function req(n)
    if cache[n] == nil then cache[n] = assert(loadfile(DIR .. 'Scripts/' .. n .. '.lua', 't', env))() or true end
    return cache[n]
end
env.require = req
local function unwrap(v) local ok, x = pcall(function() return v:get() end); return ok and x or v end
local function name(v)
    if type(v) == 'string' then return v end
    local ok, s = pcall(function() return v:ToString() end)
    if ok then return s end
    return name(v.Name)
end
local function report(ok, text) print((ok and 'OK  ' or 'BAD ') .. text) end
local QualityItems, Definitions, grades = req('quality_items'), req('vendors'), req('vendor_item_qualities')
local permits = req('augment_permit_qualities')

-- 1. The quality-range template: the row item.ini clones must hold an offer with exactly one range.
local ini = assert(io.open(DIR .. 'NBS/item.ini', 'rb')):read('a')
local source = ini:match('\nVendorBundle_QualityTemplate@[^\n=]-=%s*([%w_]+)')
local vt = StaticFindObject('/Game/Dune/Systems/Trading/DT_VendorTable.DT_VendorTable')
local rows = {}
vt:ForEachRow(function(k, v) rows[name(unwrap(k))] = unwrap(v) end)
if not rows[source] then report(false, 'template source row ' .. tostring(source) .. ' (NBS/item.ini) is gone')
else
    local view = { IsValid = function() return true end, ForEachRow = function(_, fn) fn('VendorBundle_QualityTemplate', rows[source]) end }
    local ok, template = pcall(QualityItems.template, view)
    report(ok and template ~= nil, 'template from ' .. source .. (ok and template and (': ' .. QualityItems.fingerprint(template)) or (': ' .. tostring(template))))
end

-- 2. Owned rows as NBS left them (restock cycle, no tag offers).
for _, spec in pairs(Definitions) do
    local row = rows[spec.row]
    report(row and row.m_bUseLandsraadCycle == false and row.m_CycleLengthSeconds == (spec.cycleSeconds or 7200)
        and row.m_CycleStartReferenceSeconds == 1724666400 and #row.ItemTagsThatPlayerCanBuy == 0, 'row ' .. spec.row)
end

-- 3. Every offer is a game item, and its live FName text resolves back to the catalog id.
local items = {}
StaticFindObject('/Game/Dune/Systems/Items/CDT_BaseItems.CDT_BaseItems'):ForEachRow(function(k) items[name(unwrap(k)):lower()] = true end)
local offers, missing, unresolved = 0, {}, {}
for _, spec in pairs(Definitions) do
    for id in pairs(spec.offers) do
        offers = offers + 1
        if not items[id:lower()] then missing[#missing + 1] = id end
        if QualityItems.id(FName(id):ToString(), spec.offers) ~= id then unresolved[#unresolved + 1] = id end
    end
end
report(#missing == 0, offers .. ' offers are game items' .. (#missing > 0 and (', not: ' .. table.concat(missing, ' ')) or ''))
report(#unresolved == 0, 'offer names resolve' .. (#unresolved > 0 and (', not: ' .. table.concat(unresolved, ' ')) or ''))

-- 4. Recipe grades: the author's first valid grade still holds, and every graded offer's grade is real.
local recipeOf = {} -- schematic item -> recipe
StaticFindObject('/Game/Dune/Systems/Items/DT_ItemTableSchematics.DT_ItemTableSchematics'):ForEachRow(function(k, v)
    unwrap(v).MultiSchematicStat.SchematicRecipes:ForEach(function(_, s) recipeOf[name(unwrap(k))] = name(unwrap(s).SchematicRecipeId) end)
end)
local real = {} -- recipe -> { [grade] = true } for grades without the 9999 placeholder
StaticFindObject('/Game/Dune/Systems/Crafting/DT_ItemsCraftingRecipes.DT_ItemsCraftingRecipes'):ForEachRow(function(k, v)
    local id, g, set = name(unwrap(k)), 0, {}
    unwrap(v).Recipe.IngredientsPerQuality:ForEach(function(_, q)
        local placeholder, n = false, 0
        unwrap(q).Ingredients:ForEach(function(item, amount)
            n = n + 1
            local i = name(unwrap(item))
            if (i == 'MelangeSpice' or i == 'T6RefinedResourceA') and unwrap(amount).Amount == 9999 then placeholder = true end
        end)
        if n > 0 and not placeholder then set[g] = true end
        g = g + 1
    end)
    real[id] = set
end)
local changed = {}
for recipe, min in pairs(permits) do
    local first
    for g = 0, 5 do if real[recipe] and real[recipe][g] then first = g; break end end
    if first ~= min then changed[#changed + 1] = recipe .. ' ' .. min .. '->' .. tostring(first) end
end
report(#changed == 0, 'first valid grades of the ' .. (function() local n = 0 for _ in pairs(permits) do n = n + 1 end return n end)()
    .. ' augment recipes' .. (#changed > 0 and (', changed: ' .. table.concat(changed, ' ')) or ''))
local graded, bad = 0, {}
for id in pairs(grades) do
    local q = QualityItems.grade(id)
    local recipe = recipeOf[id] or (id:gsub('_Schematic$', '') .. '_Recipe')
    graded = graded + 1
    if not (real[recipe] and real[recipe][q]) then bad[#bad + 1] = id .. '@' .. q end
end
report(#bad == 0, graded .. ' graded offers sold at a real grade' .. (#bad > 0 and (', not: ' .. table.concat(bad, ' ')) or ''))

-- 5. Completeness: every schematic sold whose recipe has a real grade above 0 is graded, and sold at the highest one
-- (the list in vendor_item_qualities.lua is by hand: the 2026-12-04 read missed 51 Blood and Ice schematics, Hannivar's
-- stillsuit among them, which the mod sold at no grade). FNames compare case-insensitively, so look up in lower case.
local recipeLower, realLower = {}, {}
for k, v in pairs(recipeOf) do recipeLower[k:lower()] = v end
for k, v in pairs(real) do realLower[k:lower()] = v end
local ungraded, sold = {}, 0
for _, spec in pairs(Definitions) do
    for id in pairs(spec.offers) do
        if id:lower():find('schematic', 1, true) then
            sold = sold + 1
            local set, top = realLower[(recipeLower[id:lower()] or ''):lower()], 0
            for g = 1, 5 do if set and set[g] then top = g end end
            if top > 0 and QualityItems.grade(id) ~= top then ungraded[#ungraded + 1] = id .. '@' .. QualityItems.grade(id) .. '<' .. top end
        end
    end
end
table.sort(ungraded)
report(#ungraded == 0, sold .. ' schematic offers, all with a real grade above 0 sold at their highest'
    .. (#ungraded > 0 and (', not: ' .. table.concat(ungraded, ' ')) or ''))
