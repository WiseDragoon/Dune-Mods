-- Read-only probe: every place the game's data hides the Regis Tank (tech tree, unlearn step, removal list, recipes, items,
-- vehicle). Field names and types come from the exe's reflection data (build 27483329): nothing walks a struct, loads an
-- asset or writes. Run it in a loaded world:  BRIDGE_TIMEOUT=100 tools/bridge.sh RegisTank/research/probe_regis_tank.lua

local DATA = '/Game/Dune/Systems/TechKnowledge/Data/'
local NODES = DATA .. 'TechTreeNodes/Vehicles/'

local function try(f) local ok, v = pcall(f) if ok then return v end return nil end
local function valid(o) return o ~= nil and try(function() return o:IsValid() end) == true end
local function p(...) print(string.format(...)) end
local function has(s) return s ~= nil and s:lower():find('tank', 1, true) ~= nil end
local function asset(dir, name)
    local o = StaticFindObject(dir .. name .. '.' .. name)
    if not valid(o) then return nil, 'not loaded' end
    if o:HasAnyFlags(EObjectFlags.RF_NeedLoad) or o:HasAnyFlags(EObjectFlags.RF_NeedPostLoad) then return nil, 'still loading' end
    return o
end
local function nameOf(o) return valid(o) and o:GetFName():ToString() or 'none' end
local function text(f) local s = try(function() return f():ToString() end) return s or '?' end
local function val(f) return tostring(try(f)) end
local function step(title, f) p('== %s', title) local ok, why = pcall(f) if not ok then p('BAD  %s', tostring(why)) end end

local function node(o)
    return string.format('%s cost %s, spent needed %s, can be bought %s, blocked %s, recipe %s', nameOf(o),
        val(function() return o.m_IntelPointsCost end), val(function() return o.m_IntelSpentRequirementOverride end),
        val(function() return o.m_bCanBePurchased end), val(function() return o.m_bIsManuallyBlocked end),
        text(function() return o.m_RecipeID.Name end))
end

step('1. the tree layout, SDT_TechTreeCategories', function()
    local dt, why = asset(DATA, 'SDT_TechTreeCategories')
    if not dt then return p('BAD  %s', why) end
    local tank = 0
    dt:ForEachRow(function(key, row)
        p('row %s "%s"', tostring(key), text(function() return row.m_Name end))
        local i = 0
        row.m_SubCategories:ForEach(function(_, e)
            i = i + 1
            local sub, list = e:get(), {}
            sub.m_ItemNodes:ForEach(function(k, v)
                local n = nameOf(k:get())
                if n:find('Tank') then tank = tank + 1 end
                list[#list + 1] = n .. '=' .. tostring(v:get())
            end)
            p('   %d "%s" spent needed %s: %d nodes%s', i, text(function() return sub.m_Name end),
                val(function() return sub.m_IntelSpentRequirement end), #list,
                tostring(key):find('Vehicle') and ': ' .. table.concat(list, ', ') or '')
        end)
    end)
    p('%s  tank nodes listed in the tree: %d', tank > 0 and 'FOUND' or 'ABSENT', tank)
end)

step('2. the tank group and nodes (next to the Sandcrawler group, which shows)', function()
    for _, g in ipairs({ 'DA_GRP_Tank', 'DA_GRP_Sandcrawler' }) do
        local o, why = asset(NODES .. 'Groups/', g)
        if not o then p('%s: %s', g, why) else
            p('%s', node(o))
            o.m_GroupNodes:ForEach(function(_, e) p('   %s', node(e:get())) end)
        end
    end
    for _, n in ipairs({ 'Chassis', 'Treads', 'Engine', 'PSU', 'BodyHull', 'CockpitHull' }) do
        local o, why = asset(NODES .. 'T6/', 'DA_REQ_T6Tank' .. n)
        p('   on its own: %s', o and node(o) or ('DA_REQ_T6Tank' .. n .. ': ' .. why))
    end
end)

step('3. the running tech system', function()
    for _, s in ipairs(FindAllOf('TechKnowledgeSubsystem') or {}) do
        if valid(s) and not s:GetFullName():find('Default__') then
            local blocked, total, tank = {}, 0, {}
            s.m_ManuallyBlockedTechTreeNodes:ForEach(function(_, e) blocked[#blocked + 1] = nameOf(e:get()) end)
            s.m_ItemNodeMap:ForEach(function(k)
                total = total + 1
                local n = k:get():ToString()
                if n:find('Tank') then tank[#tank + 1] = n end
            end)
            p('blocked by hand (%d): %s', #blocked, table.concat(blocked, ', '))
            p('known names: %d, with Tank: %s', total, #tank > 0 and table.concat(tank, ', ') or 'none')
        end
    end
    for _, c in ipairs(FindAllOf('TechKnowledgePlayerComponent') or {}) do
        if valid(c) and not c:GetFullName():find('Default__') then
            p('player: next upgrade index %s, intel points %s', val(function() return c.m_NextTechTreeUpgradeIndex end),
                val(function() return c.m_TechKnowledgePoints end))
        end
    end
end)

step('4. the steps that take tech away, DA_TechTreeUpgrades', function()
    local da, why = asset(DATA, 'DA_TechTreeUpgrades')
    if not da then return p('BAD  %s', why) end
    local u = 0
    da.Upgrades:ForEach(function(_, up)
        u = u + 1
        local st = 0
        up:get().UpgradeSteps:ForEach(function(_, e)
            st = st + 1
            local s, out = e:get(), {}
            s.EntriesToUnlearn:ForEach(function(_, n) out[#out + 1] = nameOf(n:get()) end)
            if #out > 0 then
                p('   upgrade %d step %d unlearns %s, refunds %s', u, st, table.concat(out, ', '), val(function() return s.IntelPointsToRefund end))
            end
        end)
    end)
    p('%d upgrades', u)
end)

step('5. what the game deletes from its tables, DA_ItemsAndRecipesToRemove', function()
    local da, why = asset('/Game/Dune/Systems/Items/', 'DA_ItemsAndRecipesToRemove')
    if not da then return p('INFO %s', why) end
    for _, f in ipairs({ 'm_ItemsToRemove', 'm_RecipesToRemove' }) do
        local n, out = 0, {}
        da[f]:ForEach(function(_, e)
            n = n + 1
            local s = e:get():ToString()
            if has(s) then out[#out + 1] = s end
        end)
        p('%s: %d, with tank: %s', f, n, table.concat(out, ', '))
    end
end)

local ITEMS
step('6. item rows, CDT_BaseItems', function()
    local dt, why = asset('/Game/Dune/Systems/Items/', 'CDT_BaseItems')
    if not dt then return p('BAD  %s', why) end
    ITEMS = dt
    dt:ForEachRow(function(key, row)
        local name = text(function() return row.StaticData.Name end)
        if (has(tostring(key)) or has(name)) and not tostring(key):find('^WC_') then
            local tags = {}
            row.StaticData.ItemTags.GameplayTags:ForEach(function(_, t) tags[#tags + 1] = t:get().TagName:ToString() end)
            p('   %-34s "%s" deprecated=%s %s', tostring(key), name, val(function() return row.bIsDeprecated end), table.concat(tags, ' '))
        end
    end)
end)

step('7. recipes, DT_ItemsCraftingRecipes', function()
    local dt, why = asset('/Game/Dune/Systems/Crafting/', 'DT_ItemsCraftingRecipes')
    if not dt then return p('BAD  %s', why) end
    dt:ForEachRow(function(key, row)
        local out = {}
        row.Recipe.Outcome:ForEach(function(k) out[#out + 1] = k:get().Name:ToString() end)
        local made = table.concat(out, '+')
        if has(tostring(key)) or has(made) then
            local need = {}
            row.Recipe.IngredientsPerQuality:ForEach(function(i, e)
                if i == 1 then
                    e:get().Ingredients:ForEach(function(k, v) need[#need + 1] = k:get().Name:ToString() .. ' x' .. tostring(v:get().Amount) end)
                end
            end)
            p('   %-34s -> %s%s | %s', tostring(key), made,
                ITEMS and out[1] and try(function() return ITEMS:FindRow(out[1]) end) == nil and ' (NO ITEM ROW)' or '', table.concat(need, ', '))
        end
    end)
end)

step('8. the vehicle', function()
    local dt, why = asset('/Game/Dune/Systems/Vehicles/', 'DT_VehicleSchematics')
    if not dt then p('BAD  %s', why) else
        for _, r in ipairs({ 'Tank', 'Sandcrawler' }) do
            local row = try(function() return dt:FindRow(r) end)
            if not row then p('no schematic row %s', r) else
                p('schematic %s "%s" shown in the crafting list=%s', r, text(function() return row.m_Name end),
                    val(function() return row.m_bShowInCraftingList end))
            end
        end
    end
    local cdo = StaticFindObject('/Game/Dune/Systems/Vehicles/Blueprints/GroundVehicles/BP_Tank_CHOAM.Default__BP_Tank_CHOAM_C')
    if not valid(cdo) then p('BP_Tank_CHOAM: class not loaded, its deprecated flag not read')
    elseif cdo:HasAnyFlags(EObjectFlags.RF_NeedLoad) or cdo:HasAnyFlags(EObjectFlags.RF_NeedPostLoad) then p('BP_Tank_CHOAM: still loading')
    else p('BP_Tank_CHOAM deprecated=%s', val(function() return cdo.m_bIsDeprecated end)) end
end)
step('9. the ingredients of the tank recipes, and what a working vehicle part carries', function()
    for _, n in ipairs({ 'T6RefinedResourceA', 'OldImperialComponent1', 'OldImperialComponent2', 'CobaltBar', 'MelangeSpice',
        'T2HeavyComponent', 'T2MachineComponent', 'T3MarksmanComponent', 'T4HarkSpiceSiloComponent1', 'T4HarkSpiceSiloComponent2',
        'T5FactionBaseComponent2', 'T6HoltzmanActuator' }) do
        local row = try(function() return ITEMS:FindRow(n) end)
        p('   %-26s %s', n, row and string.format('"%s" deprecated=%s', text(function() return row.StaticData.Name end),
            val(function() return row.bIsDeprecated end)) or 'NO ITEM ROW')
    end
    ITEMS:ForEachRow(function(key, row)
        local k = tostring(key)
        if k:lower():find('^sandcrawler') and k:find('_6$') then
            local tags = {}
            row.StaticData.ItemTags.GameplayTags:ForEach(function(_, t) tags[#tags + 1] = t:get().TagName:ToString() end)
            p('   %-34s "%s" deprecated=%s %s', k, text(function() return row.StaticData.Name end), val(function() return row.bIsDeprecated end), table.concat(tags, ' '))
        end
    end)
end)
p('-- done')
