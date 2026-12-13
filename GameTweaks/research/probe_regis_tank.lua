-- Read-only probe: where the deprecated "Regis Tank" parts live in the running game, and whether the tech tree hides them.
--   tools/bridge.sh GameTweaks/research/probe_regis_tank.lua
-- Named properties only (walking a struct hung and crashed the game before, see MODDING-NOTES "No settings-walk").
-- Writes nothing. Expect a 1-2 s hitch while the tables are listed. Run it only when the user is not testing.
-- Each step prints OK / BAD / INFO lines; the tables and rows matched are printed by their names, never their contents.

local PATTERN_ITEMS = 'tank'                                          -- matched on row names, loosely
local PATTERN_TABLES = 'tech|research|progress|unlock|intel|tree|vehicle|schematic|recipe|deprec'
local PART_WORDS = { 'tread', 'cockpit', 'chassis', 'hull', 'engine', 'power', 'psu', 'shield', 'shiled', 'flame', 'regis' }

local function valid(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end
local function try(f) local ok, v = pcall(f) if ok then return v end return nil end
local function str(v) if v == nil then return 'nil' end local s = try(function() return v:ToString() end) return s or tostring(v) end
local function lower(s) return string.lower(s or '') end
local function has(s, words)
    s = lower(s)
    for _, w in ipairs(words) do if s:find(w, 1, true) then return true end end
    return false
end
local function report(ok, text) print((ok and 'OK  ' or 'BAD ') .. text) end
local function info(text) print('INFO ' .. text) end

-- 1. The data tables in the world, by name (cheap: one listing, no path lookups)
local tables = {}
for _, t in ipairs(FindAllOf('DataTable') or {}) do
    if valid(t) then
        local full = try(function() return t:GetFullName() end) or ''
        local name = full:match('([^%.%s/]+)%s*$') or full
        tables[#tables + 1] = { obj = t, name = name, full = full }
    end
end
table.sort(tables, function(a, b) return a.name < b.name end)
report(#tables > 0, string.format('%d data tables loaded', #tables))

-- 2. Which tables the tech tree, research or schematics may be in (names only)
info('candidate tables (names matching tech/research/progress/unlock/intel/tree/vehicle/schematic/recipe/deprec):')
for _, t in ipairs(tables) do
    if t.name:lower():match(PATTERN_TABLES) then info('  ' .. t.full) end
end

-- 3. Rows whose key mentions "tank", in every table (key names only), and the parts among them
local hits = {}
for _, t in ipairs(tables) do
    local n = 0
    try(function()
        t.obj:ForEachRow(function(key)
            local k = str(key)
            if lower(k):find(PATTERN_ITEMS, 1, true) then
                n = n + 1
                hits[#hits + 1] = { table = t.name, key = k }
            end
        end)
    end)
end
report(#hits > 0, string.format('%d rows with "%s" in their key, across all tables', #hits, PATTERN_ITEMS))
for _, h in ipairs(hits) do
    info(string.format('  %-36s %s', h.table, h.key))
end

-- 4. The part names the user gave, matched loosely across the keys of those rows
local parts = {}
for _, h in ipairs(hits) do
    if has(h.key, PART_WORDS) then parts[#parts + 1] = h end
end
report(#parts > 0, string.format('%d rows match a Regis Tank part word', #parts))

-- 5. For each matched row: its schematic and deprecated / unique / unlock flags, read by name
local function flags(row)
    local out = {}
    for _, f in ipairs({ 'bIsDeprecated', 'bIsUnique', 'bAutoConsumeIfUnique', 'm_bShowInList', 'm_bGroupInTechTree',
                         'm_bRequiresLearning', 'bHidden', 'm_bHidden', 'bIsHidden' }) do
        local v = try(function() return row[f] end)
        if v ~= nil then out[#out + 1] = f .. '=' .. tostring(v) end
    end
    return table.concat(out, ' ')
end
for _, h in ipairs(parts) do
    local t
    for _, c in ipairs(tables) do if c.name == h.table then t = c end end
    local row = t and try(function() return t.obj:FindRow(FName(h.key, EFindName.FNAME_Find)) end)
    if valid(row) or row ~= nil then
        info(string.format('  %-36s %-44s %s', h.table, h.key, flags(row)))
    else
        info(string.format('  %-36s %-44s (row not readable by FindRow)', h.table, h.key))
    end
end

-- 6. The recipe and the assembled vehicle, if their tables are there (checked by name, no walk)
local recipes = StaticFindObject('/Game/Dune/Systems/Crafting/DT_ItemsCraftingRecipes.DT_ItemsCraftingRecipes')
report(valid(recipes), 'DT_ItemsCraftingRecipes ' .. (valid(recipes) and 'loaded' or 'not loaded'))
local vehicle = StaticFindObject('/Game/Dune/Systems/Building/Data/DT_PlaceableData_Vehicle.DT_PlaceableData_Vehicle')
report(valid(vehicle), 'DT_PlaceableData_Vehicle ' .. (valid(vehicle) and 'loaded' or 'not loaded'))
if valid(vehicle) then
    vehicle:ForEachRow(function(key)
        local k = str(key)
        if lower(k):find(PATTERN_ITEMS, 1, true) then info('  vehicle row: ' .. k) end
    end)
end
