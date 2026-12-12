-- Portals research probe 36 (DevBridge, READ-ONLY: nothing is called, nothing is hooked): probe 35 showed that getting into a vehicle is
-- Interaction:OnStartInteraction + OnCompleteInteraction on an EnterVehicleInteraction object (a new object each time), and getting out is DunePlayerController:ServerExitVehicleSeat().
-- This lists the classes around it (every function with its flag word and parameters, every property with its type), the live EnterVehicleInteraction objects (who owns them and
-- their plain property values: numbers, booleans, names, object names; structs, arrays and maps are never read), and the controller's seat functions.
--   tools/bridge.sh Portals/research/probe36_enter_vehicle.lua
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function fname(o) return valid(o) and try(function() return o:GetFName():ToString() end) or '?' end
local function cname(o) return valid(o) and try(function() return o:GetClass():GetFName():ToString() end) or '?' end
local WANTED = { Interaction = true, PlayerInteractionComponent = true, EnterVehicleInteraction = true, InteractionComponent = true, InteractionsComponent = true,
    InteractableInterface = true, EnterSeatInteraction = true }
local classes = {}
for _, c in ipairs(FindObjects(0, 'Class', nil, 0, 0, true) or {}) do
    if valid(c) then
        local full = try(function() return c:GetFullName() end) or ''
        local n = fname(c)
        if (full:find('/Script/DuneSandbox.', 1, true) and (WANTED[n] or n:find('EnterVehicle', 1, true) or n:find('InteractionsComponent', 1, true)))
            or (full:find('/Game/', 1, true) and n:find('EnterVehicle', 1, true)) then
            classes[#classes + 1] = c
        end
    end
end
table.sort(classes, function(a, b) return fname(a) < fname(b) end)
print(string.format('== %d classes', #classes))
local PLAIN = { BoolProperty = true, IntProperty = true, Int64Property = true, FloatProperty = true, DoubleProperty = true, ByteProperty = true, EnumProperty = true, NameProperty = true, ObjectProperty = true, UInt32Property = true }
for _, c in ipairs(classes) do
    local s = try(function() return c:GetSuperStruct() end)
    print(string.format('\n# %s (super %s) %s', fname(c), valid(s) and fname(s) or '?', (try(function() return c:GetFullName() end) or ''):sub(1, 90)))
    pcall(function()
        c:ForEachFunction(function(f)
            local params = {}
            pcall(function() f:ForEachProperty(function(p) params[#params + 1] = fname(p) .. ':' .. tostring(try(function() return p:GetClass():GetFName():ToString() end) or '?'):gsub('Property$', '') end) end)
            print(string.format('   fn %-44s 0x%08X (%s)', fname(f), tonumber(try(function() return f:GetFunctionFlags() end)) or 0, table.concat(params, ', ')))
        end)
    end)
    local n = 0
    pcall(function()
        c:ForEachProperty(function(p)
            n = n + 1
            print(string.format('   prop %-44s %s', fname(p), tostring(try(function() return p:GetClass():GetFName():ToString() end) or '?')))
            if n >= 60 then return true end
        end)
    end)
end

-- the live EnterVehicleInteraction objects
local live = FindAllOf('EnterVehicleInteraction') or {}
print(string.format('\n== %d live EnterVehicleInteraction objects', #live))
for i, o in ipairs(live) do
    if i > 6 then break end
    if valid(o) then
        local chain, outer = {}, o
        for _ = 1, 5 do
            outer = try(function() return outer:GetOuter() end)
            if not valid(outer) then break end
            chain[#chain + 1] = fname(outer) .. ' (' .. cname(outer) .. ')'
        end
        print(string.format('\n[%d] %s class %s; outers: %s', i, fname(o), cname(o), table.concat(chain, ' <- ')))
        local c = try(function() return o:GetClass() end)
        local depth = 0
        while valid(c) and depth < 6 do
            depth = depth + 1
            pcall(function()
                c:ForEachProperty(function(p)
                    local kind = tostring(try(function() return p:GetClass():GetFName():ToString() end) or '?')
                    if PLAIN[kind] then
                        local name = fname(p)
                        local v = try(function() return o[name] end)
                        local shown
                        if type(v) == 'userdata' then shown = valid(v) and ('object ' .. fname(v) .. ' (' .. cname(v) .. ')') or 'null or not an object' else shown = tostring(v) end
                        print(string.format('   %-12s %-36s %s', fname(c), name, shown))
                    end
                end)
            end)
            c = try(function() return c:GetSuperStruct() end)
        end
    end
end

-- the player controller's seat functions
local pc = FindFirstOf('PlayerController')
if valid(pc) then
    print('\n== controller ' .. fname(pc) .. ' (' .. cname(pc) .. '): functions with Seat / Vehicle / Interact in the name')
    local c = try(function() return pc:GetClass() end)
    local seen = {}
    local depth = 0
    while valid(c) and depth < 6 do
        depth = depth + 1
        pcall(function()
            c:ForEachFunction(function(f)
                local name = fname(f)
                local low = name:lower()
                if not seen[name] and (low:find('seat', 1, true) or low:find('vehicle', 1, true) or low:find('interact', 1, true) or low:find('possess', 1, true)) then
                    seen[name] = true
                    local params = {}
                    pcall(function() f:ForEachProperty(function(p) params[#params + 1] = fname(p) end) end)
                    print(string.format('   %-12s fn %-44s 0x%08X (%s)', fname(c), name, tonumber(try(function() return f:GetFunctionFlags() end)) or 0, table.concat(params, ', ')))
                end
            end)
        end)
        c = try(function() return c:GetSuperStruct() end)
    end
end
return string.format('%d classes, %d live objects', #classes, #live)
