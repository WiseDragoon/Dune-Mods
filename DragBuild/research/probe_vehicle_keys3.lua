-- DragBuild research (read-only): where the player's key for KB_MKB_AirVehicle_Ascend/Descend lives.
local out = {}
local function add(s) out[#out + 1] = s end
local function nameOf(o) local ok, n = pcall(function() return o:GetFName():ToString() end) return ok and n or '?' end
local function props(obj, label)
    local c = obj:GetClass()
    while c and c:IsValid() do
        local cn = nameOf(c)
        if cn == 'Object' then break end
        pcall(function()
            c:ForEachProperty(function(p)
                local pn = nameOf(p)
                local kind = p:GetClass():GetFName():ToString()
                local ok, v = pcall(function() return obj[pn] end)
                local s = tostring(ok and v)
                if ok and type(v) == 'userdata' then
                    local okN, n = pcall(function() return v:GetFullName() end)
                    if okN and n then s = n end
                    if kind == 'MapProperty' or kind == 'ArrayProperty' then
                        local okC, c2 = pcall(function() return #v end)
                        s = kind .. ' n=' .. tostring(okC and c2)
                    end
                end
                add(string.format('  %s.%s.%s (%s) = %s', label, cn, pn, kind, s:sub(1, 120)))
            end)
        end)
        local ok, sup = pcall(function() return c:GetSuperStruct() end)
        c = ok and sup or nil
    end
end
for _, cn in ipairs({ 'KeybindSettings', 'KeybindsData', 'InputPresetSettings', 'DunePlayerInputSubsystem' }) do
    local all = FindAllOf(cn) or {}
    add(cn .. ': ' .. #all .. ' instance(s)')
    for n, o in ipairs(all) do
        if n > 2 then break end
        add(' ' .. o:GetFullName())
        props(o, cn)
    end
    local def = StaticFindObject('/Script/DuneSandbox.Default__' .. cn)
    if def and def:IsValid() and #all == 0 then add(' (default object only)') props(def, 'Default__' .. cn) end
end
return table.concat(out, '\n')
