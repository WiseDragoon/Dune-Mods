-- DragBuild research (read-only): Dune's keybind list (Default__KeybindSettings.Keybinds), its element layout, and the
-- entries for the flying vehicle's ascend/descend.
local out = {}
local function add(s) out[#out + 1] = s end
local ks = StaticFindObject('/Script/DuneSandbox.Default__KeybindSettings')
local arr = ks.Keybinds
add('entries: ' .. #arr)
-- the element struct's fields, from the array property
local prop
ks:GetClass():ForEachProperty(function(p) if p:GetFName():ToString() == 'Keybinds' then prop = p end end)
local inner = prop and prop:GetInner()
local st = inner and inner:GetStruct()
local fields = {}
if st then st:ForEachProperty(function(p) fields[#fields + 1] = p:GetFName():ToString() .. ':' .. p:GetClass():GetFName():ToString() end) end
add('element ' .. tostring(st and st:GetFullName()) .. ' { ' .. table.concat(fields, ', ') .. ' }')
local function show(e)
    local parts = {}
    for _, f in ipairs(fields) do
        local n, kind = f:match('^(.-):(.*)$')
        local ok, v = pcall(function() return e[n] end)
        local s
        if not ok then s = '<err>'
        elseif kind == 'NameProperty' then s = v:ToString()
        elseif kind == 'StructProperty' then
            local okK, k = pcall(function() return v.KeyName:ToString() end)
            s = okK and ('Key ' .. k) or tostring(v)
        elseif kind == 'ArrayProperty' then
            local t = {}
            pcall(function() v:ForEach(function(_, x) local el = x:get() local okK, k = pcall(function() return el.KeyName:ToString() end) t[#t + 1] = okK and k or tostring(el) end) end)
            s = '[' .. table.concat(t, ' ') .. ']'
        elseif kind == 'TextProperty' then local okT, t = pcall(function() return v:ToString() end) s = okT and t or '?'
        else s = tostring(v) end
        parts[#parts + 1] = n .. '=' .. s
    end
    return table.concat(parts, ' | ')
end
local shown = 0
arr:ForEach(function(i, x)
    local e = x:get()
    local line = show(e)
    if line:find('AirVehicle') or i <= 2 then add('#' .. i .. ' ' .. line) shown = shown + 1 end
end)
return table.concat(out, '\n')
