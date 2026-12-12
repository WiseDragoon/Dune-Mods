-- Portals research probe 18 (DevBridge, READS ONLY): what still ties a dropped load to its Carrier (2026-12-12: after a plain drop with no portal the Assault stays on the
-- ground but is tugged along when the Carrier moves, and the Carrier will not land). Lists every physics constraint and cable component whose owner is a vehicle:
-- the two actors it joins, whether it is broken, and the cable's own numbers. Named properties only.
--   tools/bridge.sh Portals/research/probe18_constraints.lua
-- RULE: IsValid() before any method call, also on lookups.
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function fname(o) return valid(o) and try(function() return o:GetFName():ToString() end) or 'none' end
local function vec(l) if not l then return '?' end local x = try(function() return l.X end) if type(x) ~= 'number' then return '?' end return string.format('%.0f, %.0f, %.0f', x, l.Y, l.Z) end
local function owner(c) return fname(try(function() return c:GetOwner() end)) end
local function num(c, n) local v = try(function() return c[n] end) return type(v) == 'number' and string.format('%.1f', v) or tostring(v) end

for _, class in ipairs({ 'PhysicsConstraintComponent', 'CableComponent', 'PhysicsHandleComponent' }) do
    local list = FindAllOf(class) or {}
    local shown = 0
    for _, c in ipairs(list) do
        if valid(c) then
            local o = owner(c)
            if o:find('Ornithopter', 1, true) or o:find('Container', 1, true) or o:find('Vehicle', 1, true) then
                shown = shown + 1
                print(string.format('%s %s on %s  location %s', class, fname(c), o, vec(try(function() return c:K2_GetComponentLocation() end))))
                if class == 'PhysicsConstraintComponent' then
                    print('   actor 1: ' .. fname(try(function() return c.ConstraintActor1 end)) .. ', actor 2: ' .. fname(try(function() return c.ConstraintActor2 end))
                        .. ', broken: ' .. tostring(try(function() return c:IsBroken() end)) .. ', registered: ' .. tostring(try(function() return c:IsRegistered() end))
                        .. ', active: ' .. tostring(try(function() return c:IsActive() end)))
                elseif class == 'CableComponent' then
                    print('   cable length ' .. num(c, 'CableLength') .. ', end location ' .. vec(try(function() return c.EndLocation end)) .. ', attach end to: '
                        .. fname(try(function() return c.AttachEndTo.OtherActor end)) .. ', active: ' .. tostring(try(function() return c:IsActive() end)) .. ', visible: ' .. tostring(try(function() return c:IsVisible() end)))
                end
            end
        end
    end
    print(class .. ': ' .. #list .. ' in the world, ' .. shown .. ' on vehicles')
end
-- the Carrier's harness bookkeeping, the numbers only
for _, v in ipairs(FindAllOf('DuneVehicle') or {}) do
    if valid(v) and fname(v):sub(1, 9) ~= 'Default__' then
        local id = try(function() return v.m_HarnessedVehicleId end)
        local uid = valid(id) and 'a struct' or (try(function() return id.UID end))
        print(string.format('%s: harnessed id %s, root parent %s', fname(v), tostring(try(function() return id.UID end) or uid), fname(try(function() return v:GetAttachParentActor() end))))
        local cable = try(function() return v.BP_HarnessCableComponent end)
        if valid(cable) then
            print('   cable component: child ' .. fname(try(function() return cable.AttachedChildVehicle end)) .. ', retries ' .. num(cable, 'RetryCount') .. ' of ' .. num(cable, 'MaxRetries')
                .. ', active ' .. tostring(try(function() return cable:IsActive() end)))
        end
    end
end
return 'done'
