-- Research probe (DevBridge, reads only): name, class and section of the Isotope Generator and SuperCooler rows.
local function valid(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local ksl = StaticFindObject('/Script/Engine.Default__KismetSystemLibrary')
local out = {}
for _, dt in ipairs(FindAllOf('DataTable') or {}) do
    if valid(dt) and dt:GetFName():ToString() == 'CDT_PlaceableData' then
        pcall(function() dt:ForEachRow(function(row, r)
            local n = tostring(row)
            if n == 'IsotopeGenerator_Placeable' or n == 'SuperCooler_Placeable' or n == 'IceRefinery_Placeable' then
                local name, cls, slots, vol = '?', '?', '?', '?'
                pcall(function() name = r.m_DisplayName:ToString() end)
                pcall(function() cls = ksl:Conv_SoftClassReferenceToString(r.m_Placeable):ToString() end)
                pcall(function() slots, vol = r.m_InventoryMaxItemCount, r.m_InventoryMaxItemVolume end)
                out[#out + 1] = string.format('%s  "%s"  %s  slots %s vol %s', n, name, cls, tostring(slots), tostring(vol))
            end
        end) end)
    end
end
return table.concat(out, '\n')
