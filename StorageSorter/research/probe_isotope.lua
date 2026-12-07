-- Research probe (DevBridge, reads only): the Isotope Generator's and Industrial Cooling System's placeable rows (the
-- row's class and unlock), and the item templates of Isotope Fuel and Processed Ice. Every object checked first.
local function valid(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local out = {}
for _, dt in ipairs(FindAllOf('DataTable') or {}) do
    if valid(dt) then
        local n = dt:GetFName():ToString()
        local ok, rs = pcall(function() return dt.RowStruct:GetFName():ToString() end)
        if n:find('PlaceableData') then
            pcall(function() dt:ForEachRow(function(row, r)
                local l = tostring(row):lower()
                if l:find('isotope') or l:find('cool') or l:find('ice') or l:find('cryo') or l:find('freez') then
                    local cls = '?'
                    pcall(function() cls = r.m_PlaceableClass:ToString() end)
                    pcall(function() local c = r.m_ActorClass if valid(c) then cls = c:GetFullName() end end)
                    out[#out + 1] = 'row ' .. n .. ' ' .. tostring(row) .. '  ' .. tostring(cls)
                end
            end) end)
        elseif ok and rs == 'BaseItemTableRow' then
            pcall(function() dt:ForEachRow(function(template, r)
                local name = '' pcall(function() name = r.StaticData.Name:ToString() end)
                local l = name:lower()
                if l == 'isotope fuel' or l == 'processed ice' or (l:find('isotope') and not l:find('schematic')) or l:find('processed ice') then
                    local size = '?' pcall(function() size = r.StaticData.ItemSize end)
                    out[#out + 1] = string.format('item %-30s %-30s size %s', name, tostring(template), tostring(size))
                end
            end) end)
        end
    end
end
table.sort(out)
return table.concat(out, '\n')
