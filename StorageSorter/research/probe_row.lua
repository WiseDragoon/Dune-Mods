-- Research (DevBridge, reads only), 2026-12-06: the row above the container's grid in an open storage window
-- (W_PlaceableCircuitInventory_C > "CircuitBoxright"): its children, sizes and what could hold a search box.
--   tools/bridge.sh StorageSorter/research/probe_row.lua
local T = dofile('Z:/home/wisedragoon/Git/dune-mods/StorageSorter/research/lib_tree.lua')(valid, fname, full)
local inv = FindFirstOf('W_PlaceableCircuitInventory_C')
if not valid(inv) then return 'no inventory tab' end
local function named(n) return T.find(inv, n) end
for _, n in ipairs({ 'CircuitBoxright', 'VerticalBox_5', 'VertPanel1_1', 'Overlay_340', 'HorizontalBox_0', 'm_ContainerView', 'FramePanel1_2' }) do
    local w = named(n)
    if not w then
        print(n, 'not found by name')
    else
        local ds, geo = nil, nil
        pcall(function() ds = w:GetDesiredSize() end)
        pcall(function() geo = w:GetCachedGeometry():GetLocalSize() end)
        local count = 0
        pcall(function() count = w:GetChildrenCount() end)
        print(string.format('%-18s %-16s children=%d desired=%s local=%s', n, fname(w:GetClass()), count,
            ds and string.format('%.0fx%.0f', ds.X, ds.Y) or '?', geo and string.format('%.0fx%.0f', geo.X, geo.Y) or '?'))
    end
end
local row = named('CircuitBoxright')
if row then
    print('--- the row\'s children')
    for i = 0, row:GetChildrenCount() - 1 do
        local c = row:GetChildAt(i)
        local ds, geo = nil, nil
        pcall(function() ds = c:GetDesiredSize() end)
        pcall(function() geo = c:GetCachedGeometry():GetLocalSize() end)
        print(string.format('%d %s  desired=%s local=%s', i, T.line(c, 0),
            ds and string.format('%.0fx%.0f', ds.X, ds.Y) or '?', geo and string.format('%.0fx%.0f', geo.X, geo.Y) or '?'))
    end
end
print('--- panel functions available')
funcs(StaticFindObject('/Script/UMG.PanelWidget'), 'Child')
funcs(StaticFindObject('/Script/UMG.HorizontalBox'), 'Add')
funcs(StaticFindObject('/Script/UMG.VerticalBox'), 'Add')
funcs(StaticFindObject('/Script/UMG.HorizontalBoxSlot'), 'Set')
