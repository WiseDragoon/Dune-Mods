-- Research (DevBridge, READ-ONLY), 2026-12-03, for building with every base's storage. Answers:
--   1. Are the other bases' storages (and their items) reachable from where the player stands, kilometres away?
--   2. What is "build from storage" connected to right now (the build component's totem, the resources handler's
--      subscription), and which piece is selected?
--   3. The world's building cost multiplier, readable at run time?
--   tools/bridge.sh StorageSorter/research/probe_network.lua
-- Uses the mod's own Scripts from the repository (game.lua's readers). Moves nothing, hooks nothing.
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local game = dofile(ROOT .. 'game.lua')
local ok, why = game.init(N)
if not ok then return 'init failed: ' .. tostring(why) end
local function call(f) local okc, v = pcall(f) if okc then return v end end
local pc, pawn = game.player()
if not pawn then return 'no player' end
local here = pawn:K2_GetActorLocation()
print(string.format('player at (%.0f, %.0f, %.0f) m', here.X / 100, here.Y / 100, here.Z / 100))

-- ---- 1. every base: its console, whether the player may use it, its storages and whether their items read ----------
local perm = StaticFindObject('/Script/DuneSandbox.Default__BaseManagementPermissionUtils')
local totems = {}
for _, t in ipairs(FindAllOf('DunePlaceableTotem') or {}) do
    if valid(t) and not call(function() return t.m_bIsHologram end) then
        local id = call(function() return t.EntityId.m_Id end)
        local l = call(function() return t:K2_GetActorLocation() end)
        if id and id ~= 0 and l then
            totems[#totems + 1] = { id = id, path = full(t), x = l.X, y = l.Y, z = l.Z,
                name = call(function() return t.m_PlaceableDisplayCustomName:ToString() end) or '?',
                allowed = valid(perm) and call(function() return perm:IsActorAllowedToAccessLandclaimImmediate(t, pawn) end),
                dist = math.sqrt((l.X - here.X) ^ 2 + (l.Y - here.Y) ^ 2) / 100 }
        end
    end
end
table.sort(totems, function(a, b) return a.dist < b.dist end)
print(#totems .. ' base console(s):')
for _, t in ipairs(totems) do
    print(string.format('  totem %d "%s" at (%.0f, %.0f) m, %.0f m away, allowed %s', t.id, t.name, t.x / 100, t.y / 100,
        t.dist, tostring(t.allowed)))
    local stores = game.storages(t.id)
    local nStore, nOut, stacks, unread, sample = 0, 0, 0, 0, {}
    for _, s in ipairs(stores) do
        if s.kind == 'storage' then nStore = nStore + 1 else nOut = nOut + 1 end
        local items = game.items(pawn, s.inv)
        if items then
            stacks = stacks + #items
            for _, it in ipairs(items) do
                if #sample < 6 then
                    local e = game.catalogEntry(pawn, it.template, it.id)
                    sample[#sample + 1] = string.format('%d %s', it.count, e and e.name ~= '' and e.name or it.template)
                end
            end
        else
            unread = unread + 1
        end
    end
    print(string.format('    %d storages + %d outputs, %d stacks read, %d unreadable; e.g. %s', nStore, nOut, stacks, unread,
        table.concat(sample, ', ')))
    -- the first storage's inventory: its entity id (what the move command targets) and free volume
    local s1 = stores[1]
    if s1 then
        local raw = N.read(s1.inv:GetAddress() + 56, 8)
        local free, max = game.freeVolume(s1.inv)
        print(string.format('    first: %s, inventory entity %s, free volume %s of %s, %d free slots', s1.label,
            raw and string.format('%x', N.u64(raw, 0)) or '?', tostring(free), tostring(max), game.freeSlots(s1.inv)))
    end
end

-- ---- 2. build from storage: the build component, its totem, the resources subscription, the selected piece ----------
local bc = call(function() return pawn.m_DuneBuildSystemComponent end)
if valid(bc) then
    print('build component ' .. full(bc))
    props(bc, 'totem')
    props(bc, 'resource')
    local ct = call(function() return bc.m_ConnectedTotem end)
    print('  m_ConnectedTotem: ' .. (valid(ct) and (full(ct) .. ' entity ' .. tostring(call(function() return ct.EntityId.m_Id end))) or tostring(ct)))
    local bh = call(function() return bc.m_BrushHandler end)
    local brush = valid(bh) and call(function() return bh.m_BuildableBrush end)
    print('  building mode ' .. tostring(valid(bh) and call(function() return bh.m_BuildingMode end)) .. ', brush ' ..
        (valid(brush) and full(brush) or 'none'))
    if valid(brush) then
        props(brush, 'buildabletype')
        print('  brush row: ' .. tostring(call(function() return brush.m_BuildableType.Name:ToString() end)))
    end
    local rh = call(function() return bc.m_AvailableResourcesHandler end)
    if valid(rh) then
        print('resources handler ' .. full(rh))
        props(rh, 'm_')
        funcs(rh, 'resource')
        funcs(rh, 'subscri')
        local st = call(function() return rh.m_SubscribedResourcesTotem end)
        print('  subscribed totem: ' .. (valid(st) and full(st) or tostring(st)))
        local rp = call(function() return rh.m_SubscribedResourcesReferencePlaceable end)
        print('  subscribed reference placeable: ' .. (valid(rp) and full(rp) or tostring(rp)))
        local n = 0
        call(function()
            rh.m_SubscribedResourcesInventories:ForEach(function(_, e)
                n = n + 1
                local v = call(function() return e:get() end)
                if n <= 40 then print('    inventory ' .. n .. ': ' .. (valid(v) and full(v) or show(v))) end
            end)
        end)
        print('  subscribed inventories: ' .. n)
    else
        print('no resources handler')
    end
else
    print('no build component')
end

-- ---- 3. the building cost multiplier ----------------------------------------------------------------------------------
local cdo = StaticFindObject('/Script/DuneSandbox.Default__UserServerCustomSettings')
print('Default__UserServerCustomSettings.BuildingCostMultiplier = ' ..
    tostring(valid(cdo) and call(function() return cdo.BuildingCostMultiplier end)))
for _, o in ipairs(FindAllOf('UserServerCustomSettings') or {}) do
    if valid(o) then print('  instance ' .. full(o) .. ' = ' .. tostring(call(function() return o.BuildingCostMultiplier end))) end
end
return 'read only: nothing changed'
