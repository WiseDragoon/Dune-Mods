-- DragBuild research (read-only): the flying vehicles' ascend/descend keys. Lists loaded input mapping contexts and
-- input actions whose names mention a flying vehicle, their mappings (action -> key), and the classes that handle key
-- rebinding. tools/bridge.sh DragBuild/research/probe_vehicle_keys.lua
local out = {}
local function add(s) out[#out + 1] = s end
local function nameOf(o) local ok, n = pcall(function() return o:GetFName():ToString() end) return ok and n or '?' end
local function pathOf(o) local ok, n = pcall(function() return o:GetFullName() end) return ok and n or '?' end
local WORDS = { 'thopter', 'ornith', 'vehicle', 'fly', 'flight', 'ascend', 'descend', 'altitude', 'lift' }
local function interesting(n)
    local l = n:lower()
    for _, w in ipairs(WORDS) do if l:find(w, 1, true) then return true end end
    return false
end
local imcs = FindAllOf('InputMappingContext') or {}
add('InputMappingContext loaded: ' .. #imcs)
for _, m in ipairs(imcs) do
    local n = nameOf(m)
    local maps = m.Mappings
    local lines, any = {}, interesting(n)
    local count = 0
    pcall(function()
        maps:ForEach(function(_, e)
            local map = e:get()
            local a = map.Action
            local an = (a and a:IsValid()) and nameOf(a) or 'nil'
            local k = map.Key.KeyName:ToString()
            count = count + 1
            if interesting(an) or any then lines[#lines + 1] = an .. '=' .. k end
            if interesting(an) then any = true end
        end)
    end)
    if any then add(string.format('IMC %s (%d mappings): %s', pathOf(m):match('%S+$'), count, table.concat(lines, ', '))) end
end
local actions = FindAllOf('InputAction') or {}
local ia = {}
for _, a in ipairs(actions) do local n = nameOf(a) if interesting(n) then ia[#ia + 1] = n end end
table.sort(ia)
add('InputAction loaded: ' .. #actions .. '; flying-related: ' .. table.concat(ia, ', '))
-- classes that rebind keys
local classes = {}
for _, w in ipairs({ 'KeyBind', 'Keybind', 'Rebind', 'Remap', 'MappableKey', 'MappableInput', 'InputSettings', 'UserSettings', 'KeyMapping' }) do
    local list = FindObjects(0, 'Class', nil, 0, 0, false) -- (all classes)
    for _, c in ipairs(list or {}) do
        local n = nameOf(c)
        if n:find(w, 1, true) then classes[n] = pathOf(c):match('%S+$') end
    end
    break -- one pass is enough: the filter below covers every word
end
local names = {}
for n, p in pairs(classes) do names[#names + 1] = p end
table.sort(names)
add('classes: ' .. #names)
for _, p in ipairs(names) do add('  ' .. p) end
return table.concat(out, '\n')
