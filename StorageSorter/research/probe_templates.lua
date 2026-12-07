-- Research probe (DevBridge, reads only): item templates (row names) for the names the generator/deathstill/scrap
-- features need, with their size, max stack and tags.
local want = {}
for _, n in ipairs({ 'Low-grade Lubricant', 'Industrial-grade Lubricant', 'Makeshift Filter', 'Standard Filter',
    'Particulate Filter', 'Advanced Particulate Filter', 'Fuel Cell', 'Spice-infused Fuel Cell', 'Corpse',
    'Scrap Aluminum', 'Scrap Duraluminum', 'Scrap Duraliminum', 'Scrap Iron', 'Scrap Steel', 'Chromium Scraps',
    'Scrap Textile Shipment', 'Scrap Military Cache', 'Salvaged Plastic', 'Scrap Specialty Kit', 'Scrap Service Parts',
    'Scrap Machinery', 'Scrap Plastanium' }) do want[n:lower()] = n end
local found = {}
for _, dt in ipairs(FindAllOf('DataTable') or {}) do
    local ok, rs = pcall(function() return dt.RowStruct:GetFName():ToString() end)
    if ok and rs == 'BaseItemTableRow' then
        dt:ForEachRow(function(template, row)
            local name = ''
            pcall(function() name = row.StaticData.Name:ToString() end)
            local l = name:lower()
            if want[l] or l:find('corpse') or l:find('scrap') or l:find('lubricant') or l:find('filter') or l:find('fuel cell') then
                local size, stack = '?', '?'
                pcall(function() size = row.StaticData.ItemSize end)
                local tags = {}
                pcall(function() row.StaticData.ItemTags.GameplayTags:ForEach(function(_, t) tags[#tags + 1] = t:get().TagName:ToString() end) end)
                local ln = string.format('%-34s %-40s size %-6s %s', name, tostring(template), tostring(size), table.concat(tags, ' '))
                found[#found + 1] = ln
            end
        end)
    end
end
table.sort(found)
for _, l in ipairs(found) do print(l) end
return #found
