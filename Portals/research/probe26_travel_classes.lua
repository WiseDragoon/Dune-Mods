-- Portals research probe 26 (DevBridge, READ-ONLY: nothing is called, nothing is hooked): after probe 24 showed only the two dialog RPCs of the map travel
-- (ClientRequestTravelDialog -> ServerOnRequestTravelDialogClosed(true)), lists what the classes around it have: every function (with its flag word and parameters)
-- and the first properties (name and type) of each class whose name has "Travel", "Overmap" or "Journey" in /Script/DuneSandbox.
--   tools/bridge.sh Portals/research/probe26_travel_classes.lua
-- Flags worth knowing: 0x40 Net, 0x400 Native, 0x200000 NetServer (client -> server RPC), 0x1000000 NetClient (server -> client RPC), 0x4000000 BlueprintCallable.
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function fname(o) return valid(o) and try(function() return o:GetFName():ToString() end) or '?' end
local WORDS = { 'travel', 'overmap', 'journey' }
local MAX_PROPS = 60
local classes = {}
for _, c in ipairs(FindObjects(0, 'Class', nil, 0, 0, true) or {}) do
    if valid(c) then
        local full = try(function() return c:GetFullName() end) or ''
        if full:find('/Script/DuneSandbox.', 1, true) then
            local low = fname(c):lower()
            for _, w in ipairs(WORDS) do if low:find(w, 1, true) then classes[#classes + 1] = c break end end
        end
    end
end
table.sort(classes, function(a, b) return fname(a) < fname(b) end)
print(string.format('== %d classes with %s in the name', #classes, table.concat(WORDS, ' / ')))
for _, c in ipairs(classes) do
    local super = valid(try(function() return c:GetSuperStruct() end)) and fname(try(function() return c:GetSuperStruct() end)) or '?'
    print(string.format('\n# %s (super %s)', fname(c), super))
    pcall(function()
        c:ForEachFunction(function(f)
            local params = {}
            pcall(function() f:ForEachProperty(function(p) params[#params + 1] = fname(p) end) end)
            local flags = try(function() return f:GetFunctionFlags() end)
            print(string.format('   fn %-48s 0x%08X (%s)', fname(f), tonumber(flags) or 0, table.concat(params, ', ')))
        end)
    end)
    local n = 0
    pcall(function()
        c:ForEachProperty(function(p)
            n = n + 1
            print(string.format('   prop %-44s %s', fname(p), tostring(try(function() return p:GetClass():GetFName():ToString() end) or '?')))
            if n >= MAX_PROPS then return true end
        end)
    end)
end
return string.format('%d classes listed', #classes)
