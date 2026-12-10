-- Research (DevBridge, READS ONLY, class objects only: no widget instance is touched), 2026-12-10, for the item "Favorite" feature:
-- the Recycler window's and the NPC sell/trade window's widget classes: names, parents, properties, functions.
--   tools/bridge.sh StorageSorter/research/classes_recycler_sell.lua
local pats = { 'recycl', 'sell', 'vendor', 'merchant', 'shop', 'tradewindow', 'barter' }
local function hit(name)
    local l = name:lower()
    for _, p in ipairs(pats) do if l:find(p, 1, true) then return true end end
    return false
end
local function fname(o) return o:GetFName():ToString() end
local out, deep = {}, {}
for _, kind in ipairs({ 'WidgetBlueprintGeneratedClass' }) do
    for _, c in ipairs(FindObjects(0, kind, nil, 0, 0, true) or {}) do
        if valid(c) then
            local name = fname(c)
            if hit(name) and name:find('^W_') then
                local super = '?'
                pcall(function() super = fname(c:GetSuperStruct()) end)
                out[#out + 1] = string.format('%s < %s', name, super)
                if name:find('Recycler', 1, true) or name:find('Sell', 1, true) then deep[#deep + 1] = c end
            end
        end
    end
end
table.sort(out)
print(table.concat(out, '\n'))
print('-- detail')
for _, c in ipairs(deep) do
    if valid(c) then
        local props, funcs = {}, {}
        pcall(function() c:ForEachProperty(function(p) props[#props + 1] = fname(p) .. ':' .. fname(p:GetClass()) end) end)
        pcall(function() c:ForEachFunction(function(f) funcs[#funcs + 1] = fname(f) end) end)
        print(fname(c) .. '\n  props: ' .. table.concat(props, ', ') .. '\n  funcs: ' .. table.concat(funcs, ', '))
    end
end
