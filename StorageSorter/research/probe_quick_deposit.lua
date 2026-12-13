-- Research probe (DevBridge, READS ONLY), 2026-12-10: what the game's Quick Deposit is made of, for a Quick Deposit on the
-- Storage Terminal and Dump that takes everything the whole network holds.
--   tools/bridge.sh StorageSorter/research/probe_quick_deposit.lua
-- 1. the property names (kind, offset, size) and function names of PlaceableActionStorageQuickDeposit, up to PlayerAction
--    (names only: no value is read)
-- 2. the interaction list of one placed piece of each storage class (do all of them offer Quick Deposit?)
-- 3. the player's own inventories (name, slots, stacks): which inventories a Quick Deposit could draw from
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local game = dofile(ROOT .. 'game.lua')
if not game.init(N) then return 'init failed' end
local pc, pawn = game.player()
if not (pc and pawn) then return 'no player' end
local out = {}
local function say(s) out[#out + 1] = s end
local function try(title, f)
    say('== ' .. title)
    local ok, err = pcall(f)
    if not ok then say('   ERROR ' .. tostring(err)) end
end

local function classOf(path) local k = StaticFindObject(path) return valid(k) and k or nil end

local function dumpClass(k)
    local c = k
    for _ = 1, 8 do
        if not valid(c) then break end
        local level = c:GetFName():ToString()
        say('  ' .. level)
        c:ForEachProperty(function(p)
            local size = N.layout and N.layout(p)
            say(string.format('    prop %-40s %-22s +%-5d size %s', p:GetFName():ToString(), p:GetClass():GetFName():ToString(),
                p:GetOffset_Internal(), tostring(size)))
        end)
        pcall(function()
            c:ForEachFunction(function(f) say('    func ' .. f:GetFName():ToString()) end)
        end)
        if level == 'PlayerAction' then break end
        c = c:GetSuperStruct()
    end
end

try('PlaceableActionStorageQuickDeposit', function()
    local k = classOf('/Script/DuneSandbox.PlaceableActionStorageQuickDeposit')
    if not k then say('   class not found') return end
    dumpClass(k)
end)

try('StoragePlaceableQuickDepositInteraction (native)', function()
    local k = classOf('/Script/DuneSandbox.StoragePlaceableQuickDepositInteraction')
    if not k then say('   class not found') return end
    local c = k
    for _ = 1, 6 do
        if not valid(c) then break end
        local level = c:GetFName():ToString()
        say('  ' .. level)
        if level == 'Interaction' then break end
        c:ForEachProperty(function(p) say(string.format('    prop %-40s %-22s +%d', p:GetFName():ToString(), p:GetClass():GetFName():ToString(), p:GetOffset_Internal())) end)
        pcall(function() c:ForEachFunction(function(f) say('    func ' .. f:GetFName():ToString()) end) end)
        c = c:GetSuperStruct()
    end
end)

try('interaction lists of the storage classes', function()
    local mine = pawn:K2_GetActorLocation()
    for _, cls in ipairs({ 'BP_SpiceSiloContainer_C', 'BP_ItemContainerBase_C', 'BP_StorageContainer_C', 'BP_MediumStorageContainer_C' }) do
        local shown = 0
        for _, a in ipairs(FindAllOf(cls) or {}) do
            local holo, row, name = false, '?', '?'
            pcall(function() holo = a.m_bIsHologram end)
            pcall(function() row = a.m_BuildingType.Name:ToString() end)
            pcall(function() name = a.m_PlaceableDisplayCustomName:ToString() end)
            local class = a:GetClass():GetFName():ToString()
            if valid(a) and not holo and shown < 3 and not row:find('WC_', 1, true) then
                shown = shown + 1
                local l = a:K2_GetActorLocation()
                local d = math.sqrt((l.X - mine.X) ^ 2 + (l.Y - mine.Y) ^ 2 + (l.Z - mine.Z) ^ 2) / 100
                local lines = {}
                local comp = a.m_InteractionsComponent
                local list = valid(comp) and comp.m_InteractionList
                if list then
                    for i = 1, list:GetArrayNum() do
                        local k
                        local okGet, v = pcall(function() return list[i]:get() end)
                        if okGet then k = v else k = list[i] end -- as G.setPrompts reads it
                        local ctx = '?'
                        if valid(k) then
                            pcall(function() ctx = k:GetCDO().m_InputContext.Name:ToString() end)
                            lines[#lines + 1] = k:GetFName():ToString() .. '(' .. ctx .. ')'
                        else
                            lines[#lines + 1] = 'invalid'
                        end
                    end
                end
                say(string.format('  %-28s %-30s %5.1f m name "%s": %s', class, row, d, name, table.concat(lines, ', ')))
            end
        end
        if shown == 0 then say('  ' .. cls .. ': none placed') end
    end
end)

try('the player\'s inventories', function()
    local mine = pawn:GetFName():ToString()
    local list = {}
    for _, inv in ipairs(FindAllOf('ItemInventory') or {}) do
        if valid(inv) then
            local full = inv:GetFullName()
            if full:find(mine, 1, true) then
                local items = game.items(pawn, inv) or {}
                local max
                pcall(function() max = inv.m_InitialMaxItemCount end)
                local vol
                pcall(function() vol = inv.m_MaxItemVolume end)
                list[#list + 1] = string.format('  %-70s slots %-5s vol %-10s stacks %d', (full:gsub('^.-' .. mine:gsub('%p', '%%%0') .. '%.', '')),
                    tostring(max), tostring(vol), #items)
            end
        end
    end
    table.sort(list)
    for _, l in ipairs(list) do say(l) end
    if #list == 0 then say('  none found') end
end)

return table.concat(out, '\n')
