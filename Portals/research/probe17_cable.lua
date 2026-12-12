-- Portals research probe 17 (DevBridge, READS ONLY): the Carrier's harness cable component and the dropped vehicle, positions and velocities, to see what still
-- ties them after a Carrier trip with a load (probe 16 showed no harness link on either vehicle, yet the user's Assault moves with the Carrier).
--   tools/bridge.sh Portals/research/probe17_cable.lua       (run it again a second later while the user moves the Carrier: the two sets of numbers are compared)
-- RULE: IsValid() before any method call, also on lookups.
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function fname(o) return valid(o) and try(function() return o:GetFName():ToString() end) or '?' end
local function vec(l) if not l then return '?' end local x = try(function() return l.X end) if type(x) ~= 'number' then return '?' end return string.format('%.0f, %.0f, %.0f', x, l.Y, l.Z) end
local function plain(x)
    if type(x) == 'number' or type(x) == 'boolean' or type(x) == 'string' then return tostring(x) end
    if valid(x) then return '<object ' .. (try(function() return x:GetFullName() end) or '?') .. '>' end
    if type(x) == 'userdata' then
        local X = try(function() return x.X end)
        if type(X) == 'number' then return vec(x) end
        local ok, s = pcall(function() return x:ToString() end)
        if ok and type(s) == 'string' then return s end
    end
end

local carrier, assault
for _, v in ipairs(FindAllOf('DuneVehicle') or {}) do
    if valid(v) and fname(v):sub(1, 9) ~= 'Default__' then
        local c = fname(try(function() return v:GetClass() end))
        if c:find('Transport', 1, true) then carrier = v end
        if c:find('Medium', 1, true) then assault = v end
    end
end
if not carrier then return 'no carrier' end
print('time ' .. string.format('%.2f', try(function() return StaticFindObject('/Script/Engine.Default__GameplayStatics'):GetRealTimeSeconds(FindFirstOf('PlayerController')) end) or 0))
print('carrier at ' .. vec(try(function() return carrier:K2_GetActorLocation() end)) .. ' velocity ' .. vec(try(function() return carrier:GetVelocity() end)))
if assault then
    print('assault at ' .. vec(try(function() return assault:K2_GetActorLocation() end)) .. ' velocity ' .. vec(try(function() return assault:GetVelocity() end))
        .. ' awake ' .. tostring(try(function() return assault.m_bIsImmediatePhysicsAwake end)) .. ' keep ' .. tostring(try(function() return assault.m_KeepImmediatePhysicsAwake end)))
end
local cable = try(function() return carrier.BP_HarnessCableComponent end)
if not valid(cable) then return 'no cable component' end
print('cable component ' .. fname(cable) .. ' (' .. fname(try(function() return cable:GetClass() end)) .. ') at ' .. vec(try(function() return cable:K2_GetComponentLocation() end)))
local k, depth, lines = try(function() return cable:GetClass() end), 0, 0
while valid(k) and depth < 40 and lines < 150 do
    local owner = fname(k)
    if owner == 'Object' then break end
    pcall(function()
        k:ForEachProperty(function(p)
            local name = fname(p)
            local shown = plain(try(function() return cable[name] end))
            if shown and lines < 150 then lines = lines + 1 print(string.format('  %-40s %s  (%s)', name, shown, owner)) end
        end)
    end)
    k = try(function() return k:GetSuperStruct() end)
    depth = depth + 1
end
local fs = {}
pcall(function() cable:GetClass():ForEachFunction(function(f) fs[#fs + 1] = fname(f) end) end)
print('cable class functions: ' .. table.concat(fs, ', '))
return 'done'
