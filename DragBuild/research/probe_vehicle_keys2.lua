-- DragBuild research (read-only): how the flying vehicle's ascend/descend keys are expressed and rebound.
local out = {}
local function add(s) out[#out + 1] = s end
local function nameOf(o) local ok, n = pcall(function() return o:GetFName():ToString() end) return ok and n or '?' end
local function cls(o) local ok, n = pcall(function() return o:GetClass():GetFName():ToString() end) return ok and n or '?' end
local function try(f) local ok, v = pcall(f) if ok then return v end return '<' .. tostring(v):sub(1, 80) .. '>' end
local imc = StaticFindObject('/Game/Dune/Input/Vehicles/IMC_FlyingVehiclePilot.IMC_FlyingVehiclePilot')
add('IMC valid: ' .. tostring(imc and imc:IsValid()))
imc.Mappings:ForEach(function(i, e)
    local m = e:get()
    local key = m.Key.KeyName:ToString()
    if key == 'SpaceBar' or key == 'LeftControl' or key == 'W' or key == 'A' then
        local mods = {}
        pcall(function()
            m.Modifiers:ForEach(function(_, me)
                local mo = me:get()
                local c = cls(mo)
                local extra = ''
                if c:find('Swizzle') then extra = ' Order=' .. tostring(try(function() return mo.Order end)) end
                if c:find('Negate') then extra = string.format(' X=%s Y=%s Z=%s', tostring(try(function() return mo.bX end)),
                    tostring(try(function() return mo.bY end)), tostring(try(function() return mo.bZ end))) end
                mods[#mods + 1] = c .. extra
            end)
        end)
        local pmk = try(function() local s = m.PlayerMappableKeySettings return s and s:IsValid() and (cls(s) .. ' name=' .. s.Name:ToString()) or 'none' end)
        add(string.format('#%d %s: modifiers [%s] | bIsPlayerMappable=%s | options.Name=%s | SettingBehavior=%s | PlayerMappableKeySettings=%s',
            i, key, table.concat(mods, ', '), tostring(try(function() return m.bIsPlayerMappable end)),
            tostring(try(function() return m.PlayerMappableOptions.Name:ToString() end)),
            tostring(try(function() return m.SettingBehavior end)), tostring(pmk)))
    end
end)
for _, p in ipairs({ '/Script/EnhancedInput.EnhancedInputUserSettings', '/Script/EnhancedInput.PlayerMappableKeySettings',
    '/Script/EnhancedInput.PlayerMappableInputConfig', '/Script/EnhancedInput.EnhancedPlayerMappableKeyProfile',
    '/Script/EnhancedInput.EnhancedInputLocalPlayerSubsystem' }) do
    local o = StaticFindObject(p)
    add(p .. ': ' .. tostring(o and o:IsValid()))
end
local sub = FindFirstOf('EnhancedInputLocalPlayerSubsystem')
add('subsystem: ' .. tostring(sub and sub:IsValid() and sub:GetFullName()))
-- the subsystem's callable functions
local fns = {}
local c = StaticFindObject('/Script/EnhancedInput.EnhancedInputLocalPlayerSubsystem')
while c and c:IsValid() do
    pcall(function() c:ForEachFunction(function(f) fns[#fns + 1] = nameOf(c) .. ':' .. nameOf(f) end) end)
    local ok, sup = pcall(function() return c:GetSuperStruct() end)
    c = ok and sup or nil
end
add('functions: ' .. table.concat(fns, ', '))
-- Dune classes about keys or input
local names = {}
for _, k in ipairs(FindObjects(0, 'Class', nil, 0, 0, true) or {}) do
    local n = nameOf(k)
    local path = try(function() return k:GetFullName() end)
    if type(path) == 'string' and path:find('/Script/DuneSandbox', 1, true) and (n:find('Key') or n:find('Input') or n:find('Binding') or n:find('Control')) then
        names[#names + 1] = n
    end
end
table.sort(names)
add('DuneSandbox classes with Key/Input/Binding/Control (' .. #names .. '): ' .. table.concat(names, ', '))
return table.concat(out, '\n')
