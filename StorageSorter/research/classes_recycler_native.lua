-- Research (DevBridge, READS ONLY, class objects only), 2026-12-10: the native classes behind the Recycler window.
local function fname(o) return o:GetFName():ToString() end
for _, n in ipairs({ 'RecyclerMenuWidget', 'RepairStationListWidget', 'RepairStationListEntryWidget', 'RecyclerStationWidget' }) do
    local c = StaticFindObject('/Script/DuneSandbox.' .. n)
    if valid(c) then
        local cur, depth = c, 0
        while valid(cur) and depth < 6 do
            local nm = fname(cur)
            if nm == 'UserWidget' or nm == 'Widget' or nm == 'Object' or nm == 'CommonUserWidget' then break end
            local props, funcs = {}, {}
            pcall(function() cur:ForEachProperty(function(p) props[#props + 1] = fname(p) .. ':' .. fname(p:GetClass()) end) end)
            pcall(function() cur:ForEachFunction(function(f) funcs[#funcs + 1] = fname(f) end) end)
            print(n .. ' / ' .. nm .. '\n  props: ' .. table.concat(props, ', ') .. '\n  funcs: ' .. table.concat(funcs, ', '))
            cur = cur:GetSuperStruct()
            depth = depth + 1
        end
    else
        print(n .. ': not found')
    end
end
