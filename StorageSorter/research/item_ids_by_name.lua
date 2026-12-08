-- Research probe (DevBridge, reads only), 2026-12-08: the template ids of items whose display name contains one of PATTERNS (lower case),
-- read from every BaseItemTableRow table, as the sorter's G.itemNames does. Header: local PATTERNS = { 'complex', 'servok' }
local out, seen = {}, {}
for _, dt in ipairs(FindAllOf('DataTable') or {}) do
    local ok, rs = pcall(function() return dt.RowStruct:GetFName():ToString() end)
    if ok and rs == 'BaseItemTableRow' then
        pcall(function()
            dt:ForEachRow(function(template, row)
                local ok2, name = pcall(function() return row.StaticData.Name:ToString() end)
                if ok2 and name and name ~= '' then
                    local low = name:lower()
                    for _, p in ipairs(PATTERNS) do
                        if low:find(p, 1, true) and not seen[template] then
                            seen[template] = true
                            out[#out + 1] = string.format('%-34s %s', template, name)
                        end
                    end
                end
            end)
        end)
    end
end
table.sort(out)
return #out .. ' rows\n' .. table.concat(out, '\n')
