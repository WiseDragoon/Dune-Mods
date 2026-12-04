-- Research probe, step A (DevBridge): reads only. Run probe_storages.lua first (it fills S.storages).
--   1. The item accessors' parameters and their structs (reflection).
--   2. The item-id array of the three nearest storages: a TArray<int64> (one entry per slot, 0 = empty) at
--      m_VolumeTracker - 144 in ItemInventory (a layout fact WPS_Framework's profile.lua relies on), and their
--      volume used/max (InventoryVolumeTracker +56/+60, same source). Plain memory reads through the bridge.
--   3. The move action's fields and ItemInventory's functions, for the next steps.
-- Leaves S.items = { { storage, slot, id } }.
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/native.lua')
if not N.available() then return 'the native bridge (version ' .. N.VERSION .. ') is not loaded' end
local D = dofile('Z:/home/wisedragoon/Git/dune-mods/StorageSorter/research/dump.lua')
local SCRIPT = '/Script/DuneSandbox.'
local function find(path) local o = StaticFindObject(path) if valid(o) then return o end end

for _, fname in ipairs({ 'GameItemStaticDataComponent_BlueprintAcessLibrary:FglGetGameItemStaticDataComponent',
        'ItemStackAndDurabilityComponent_BlueprintAcessLibrary:FglGetItemStackAndDurabilityComponent',
        'ItemInventoryComponent_BlueprintAcessLibrary:FglGetItemInventoryComponent' }) do
    local fn = find(SCRIPT .. fname)
    if not fn then print('--- ' .. fname .. ': not found') else
        print('--- ' .. fname .. ': parameters ' .. tostring(N.size(fn, 'params')) .. ' bytes')
        local params = N.params(fn)
        if not params then print('  (layout unreadable)') else
            for name, p in pairs(params) do
                print(string.format('  %-30s %-15s @%-4d %4d bytes  flags 0x%x%s', name, p.kind, p.offset, p.size, p.flags,
                    p.input and '  INPUT' or ''))
            end
        end
        fn:ForEachProperty(function(p)
            local _, s = N.kind(p)
            if s then
                print('  struct ' .. s:GetFullName() .. ' (' .. tostring(N.size(s, 'struct')) .. ' bytes)')
                D.fields(s, print, nil, 0, 1, '    ')
            end
        end)
    end
end

local inventoryClass = find(SCRIPT .. 'ItemInventory')
local trackerAt, trackerKind
inventoryClass:ForEachProperty(function(p)
    if p:GetFName():ToString() == 'm_VolumeTracker' then trackerAt, trackerKind = p:GetOffset_Internal(), N.kind(p) end
end)
print(string.format('--- ItemInventory.m_VolumeTracker: %s @%s', tostring(trackerKind), tostring(trackerAt)))
if not trackerAt then return 'no m_VolumeTracker' end

S.items = {}
for i = 1, math.min(3, #(S.storages or {})) do
    local e = S.storages[i]
    local inv = find(e.inv)
    if not inv then print(e.name .. ': inventory gone') else
        local base = inv:GetAddress()
        local received = inv:IsInitialContentReceived()
        local head = N.read(base + trackerAt - 144, 16)
        local a = head and N.array(head, 0)
        print(string.format('--- %s (%s): content received %s, array %s', e.name, e.row, tostring(received),
            a and string.format('%d of %d at 0x%x', a.count, a.max, a.data) or 'unreadable'))
        if a and a.data > 0x10000 and a.count > 0 and a.count <= 1000 and a.max >= a.count then
            local ids = N.read(a.data, a.count * 8)
            for slot = 0, (ids and a.count or 0) - 1 do
                local id = N.u64(ids, slot * 8)
                if id ~= 0 then
                    print(string.format('  slot %2d: %016x', slot, id))
                    S.items[#S.items + 1] = { storage = i, slot = slot, id = id }
                end
            end
        end
        local trackerBase
        if trackerKind == 'ObjectProperty' then
            local ptr = N.read(base + trackerAt, 8)
            trackerBase = ptr and N.u64(ptr, 0)
        elseif trackerKind == 'StructProperty' then
            trackerBase = base + trackerAt
        end
        local t = trackerBase and trackerBase > 0x10000 and N.read(trackerBase + 56, 8)
        print('  volume max ' .. (t and string.format('%.1f, used %.1f', N.f32(t, 0), N.f32(t, 4)) or '(unreadable)'))
    end
end

print('--- InventoryActionMoveItem'); props(SCRIPT .. 'InventoryActionMoveItem')
print('--- ItemInventory functions'); funcs(SCRIPT .. 'ItemInventory')
return #S.items .. ' item(s) found'
