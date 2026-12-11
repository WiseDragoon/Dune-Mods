-- Portals research probe 6 (DevBridge, READS ONLY): how a Carrier Ornithopter holds a container or a vehicle, so a trip can
-- be priced with its load.   tools/bridge.sh Portals/research/probe6_carrier.lua
--  A) properties and functions with carry / cargo / hook / tether / winch / grab / dock / payload / tow / hitch in their
--     names, on the vehicle classes (the classes' own fields, no instance needed);
--  B) every Carrier Ornithopter and container vehicle in the world: those properties' plain values and object names,
--     the actor's attach parent, and its components' names.
-- Run it twice: once with the container set down (done 2026-12-11, Portals/research/probe6_carrier.out), once with the Carrier
-- holding it (or another vehicle): the user hooks it up and says when it hangs, only then is it run.
-- RULE: IsValid() before any method call, also on lookups.
local WORDS = { 'carr', 'cargo', 'hook', 'tether', 'winch', 'grab', 'dock', 'payload', 'tow', 'hitch', 'haul', 'attached', 'harness', 'cable' }
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function fname(o) return valid(o) and try(function() return o:GetFName():ToString() end) or '?' end
local function match(name)
    local low = name:lower()
    for _, w in ipairs(WORDS) do if low:find(w, 1, true) then return true end end
    return false
end

print('== A) class members')
for _, path in ipairs({ '/Script/DuneSandbox.DuneVehicle', '/Script/DuneSandbox.DuneOrnithopter',
    '/Script/DuneSandbox.DuneContainerVehicle' }) do
    local c = try(function() return StaticFindObject(path) end)
    if valid(c) then
        print(path)
        for _, w in ipairs(WORDS) do props(c, w) funcs(c, w) end
    else
        print(path .. ' not found')
    end
end

print('== B) vehicles in the world')
for _, v in ipairs(FindAllOf('DuneVehicle') or {}) do
    if valid(v) and fname(v):sub(1, 9) ~= 'Default__' then
        local cname = fname(try(function() return v:GetClass() end))
        if cname:find('Transport', 1, true) or cname:find('Container', 1, true) then
            local l = try(function() return v:K2_GetActorLocation() end)
            local parent = try(function() return v:GetAttachParentActor() end)
            print(string.format('-- %s at %s  attach parent: %s', fname(v), l and string.format('%.0f %.0f %.0f', l.X, l.Y, l.Z) or '?',
                valid(parent) and fname(parent) or 'none'))
            local cls = try(function() return v:GetClass() end)
            local depth = 0
            while valid(cls) and depth < 40 do
                pcall(function()
                    cls:ForEachProperty(function(p)
                        local name = fname(p)
                        if match(name) then
                            local x = try(function() return v[name] end)
                            local shown
                            if type(x) == 'number' or type(x) == 'boolean' or type(x) == 'string' then
                                shown = tostring(x)
                            elseif valid(x) then
                                shown = '<object ' .. (try(function() return x:GetFullName() end) or '?') .. '>'
                            elseif type(x) == 'userdata' then
                                shown = try(function() return x:ToString() end)
                            end
                            print(string.format('   %-40s %s', name, tostring(shown or '(not a plain value)')))
                        end
                    end)
                end)
                cls = try(function() return cls:GetSuperStruct() end)
                depth = depth + 1
            end
            -- the harness state itself: IsBeingHarnessed(), m_HarnessParent's name, the actor's root attachment (an attach parent
            -- would be the carrier, a cable link would not) and the fields of m_HarnessedVehicleId (to match a carrier to its load)
            print('   IsBeingHarnessed: ' .. tostring(try(function() return v:IsBeingHarnessed() end)))
            local hp = try(function() return v.m_HarnessParent end)
            print('   m_HarnessParent: ' .. (valid(hp) and (try(function() return hp:GetFullName() end) or '?') or 'none'))
            local root = try(function() return v:K2_GetRootComponent() end)
            local rp = valid(root) and try(function() return root:GetAttachParent() end)
            print('   root attach parent: ' .. (valid(rp) and (try(function() return rp:GetFullName() end) or '?') or 'none'))
            local hid = try(function() return v.m_HarnessedVehicleId end)
            if type(hid) == 'userdata' then
                local line = {}
                pcall(function()
                    local st = StaticFindObject('/Script/CoreUObject.PersistenceActorId')
                    st:ForEachProperty(function(q)
                        local qn = fname(q)
                        local qv = try(function() return hid[qn] end)
                        line[#line + 1] = qn .. '=' .. tostring(type(qv) == 'userdata' and (try(function() return qv:ToString() end) or '(struct)') or qv)
                    end)
                end)
                print('   m_HarnessedVehicleId: ' .. table.concat(line, ', '))
            end
            -- the harness components (the Carrier has a BP_HarnessCableComponent): every plain value, at most 60 lines
            local list = try(function() return v:K2_GetComponentsByClass(StaticFindObject('/Script/Engine.ActorComponent')) end)
            local lines = 0
            for _, c in ipairs(type(list) == 'table' and list or {}) do
                if valid(c) and fname(try(function() return c:GetClass() end)):lower():find('harness', 1, true) then
                    print('   component ' .. fname(c) .. ' (' .. fname(try(function() return c:GetClass() end)) .. ')')
                    local k = try(function() return c:GetClass() end)
                    local d = 0
                    while valid(k) and d < 40 and lines < 60 do
                        pcall(function()
                            k:ForEachProperty(function(p)
                                local name = fname(p)
                                local x = try(function() return c[name] end)
                                local shown
                                if type(x) == 'number' or type(x) == 'boolean' or type(x) == 'string' then shown = tostring(x)
                                elseif valid(x) then shown = '<object ' .. (try(function() return x:GetFullName() end) or '?') .. '>' end
                                if shown and lines < 60 then lines = lines + 1 print(string.format('      %-38s %s', name, shown)) end
                            end)
                        end)
                        k = try(function() return k:GetSuperStruct() end)
                        d = d + 1
                    end
                end
            end
        end
    end
end
return 'done'
