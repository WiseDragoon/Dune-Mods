-- Portals research probe 20 (DevBridge, READS ONLY): a snapshot of the Carrier and the Assault Ornithopter, as much state as can be read safely, so two runs can be
-- compared with diff (2026-12-12: rebuilt pair, before the first drop / after a plain drop / after a portal trip). Walks the class chain once and reads only plain values
-- (bool, number, name, string, enum), object names and vectors / ids of the structs; arrays, maps and other structs are counted, not read.
--   tools/bridge.sh Portals/research/probe20_snapshot.lua > Portals/research/probe20_<when>.out
-- RULE: IsValid() before any method call, also on lookups. Never walk UserServerCustomSettings (hangs the bridge).
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function fname(o) return valid(o) and try(function() return o:GetFName():ToString() end) or 'none' end
local function vec(l) if not l then return '?' end local x = try(function() return l.X end) if type(x) ~= 'number' then return '?' end return string.format('%.1f, %.1f, %.1f', x, l.Y, l.Z) end
local function rot(r) if not r then return '?' end local p = try(function() return r.Pitch end) if type(p) ~= 'number' then return '?' end return string.format('pitch %.2f, yaw %.2f, roll %.2f', p, r.Yaw, r.Roll) end
local function s(v) if type(v) == 'number' then return string.format('%.6g', v) end return tostring(v) end

local function typeOf(p)
    local full = try(function() return p:GetFullName() end)
    return type(full) == 'string' and full:match('^(%S+)') or '?'
end
local PLAIN = { BoolProperty = true, IntProperty = true, Int8Property = true, Int16Property = true, Int64Property = true, UInt16Property = true, UInt32Property = true,
    UInt64Property = true, FloatProperty = true, DoubleProperty = true, ByteProperty = true, EnumProperty = true, NameProperty = true, StrProperty = true }

local function snapshot(v)
    print('== ' .. (try(function() return v:GetFullName() end) or fname(v)))
    print('class chain:')
    local cls, depth = try(function() return v:GetClass() end), 0
    local chain = {}
    while valid(cls) and depth < 40 do chain[#chain + 1] = cls depth = depth + 1 cls = try(function() return cls:GetSuperStruct() end) end
    local names = {}
    for _, c in ipairs(chain) do names[#names + 1] = fname(c) end
    print('  ' .. table.concat(names, ' > '))
    print('actor:')
    print('  location ' .. vec(try(function() return v:K2_GetActorLocation() end)) .. ', rotation ' .. rot(try(function() return v:K2_GetActorRotation() end))
        .. ', scale ' .. vec(try(function() return v:GetActorScale3D() end)) .. ', velocity ' .. vec(try(function() return v:GetVelocity() end)))
    print('  owner ' .. fname(try(function() return v:GetOwner() end)) .. ', instigator ' .. fname(try(function() return v:GetInstigator() end))
        .. ', attach parent ' .. fname(try(function() return v:GetAttachParentActor() end)) .. ', level ' .. fname(try(function() return v:GetLevel() end)))
    print('  collision enabled ' .. s(try(function() return v:GetActorEnableCollision() end)) .. ', tick ' .. s(try(function() return v:IsActorTickEnabled() end))
        .. ', hidden ' .. s(try(function() return v:IsHidden() end)) .. ', life span ' .. s(try(function() return v:GetLifeSpan() end))
        .. ', IsBeingHarnessed ' .. s(try(function() return v:IsBeingHarnessed() end)) .. ', net mode ' .. s(try(function() return v:GetNetMode() end))
        .. ', local role ' .. s(try(function() return v.Role end)) .. ', remote role ' .. s(try(function() return v.RemoteRole end)))
    local root = try(function() return v:K2_GetRootComponent() end)
    if valid(root) then
        print('  root ' .. fname(root) .. ' (' .. fname(try(function() return root:GetClass() end)) .. '): collision ' .. s(try(function() return root:GetCollisionEnabled() end))
            .. ', profile ' .. s(try(function() return root:GetCollisionProfileName():ToString() end)) .. ', mobility ' .. s(try(function() return root.Mobility end))
            .. ', mass ' .. s(try(function() return root:GetMass() end)) .. ', linear damping ' .. s(try(function() return root:GetLinearDamping() end))
            .. ', angular damping ' .. s(try(function() return root:GetAngularDamping() end)))
        local b = try(function() return root.Bounds end)
        if b then print('  root bounds: origin ' .. vec(try(function() return b.Origin end)) .. ', extent ' .. vec(try(function() return b.BoxExtent end)) .. ', radius ' .. s(try(function() return b.SphereRadius end))) end
    end
    local comps = try(function() return v:K2_GetComponentsByClass(StaticFindObject('/Script/Engine.ActorComponent')) end)
    if comps then
        local list = {}
        pcall(function() comps:ForEach(function(_, c) local o = c:get() if valid(o) then list[#list + 1] = fname(o) .. ' (' .. fname(try(function() return o:GetClass() end)) .. ')' end end) end)
        table.sort(list)
        print('components (' .. #list .. '):')
        for _, n in ipairs(list) do print('  ' .. n) end
    else
        print('components: not readable')
    end
    for _, c in ipairs(chain) do
        local owner = fname(c)
        if owner == 'Actor' or owner == 'Object' then break end
        print('properties of ' .. owner .. ':')
        local skipped = 0
        pcall(function()
            c:ForEachProperty(function(p)
                local name, kind = fname(p), typeOf(p)
                local x = try(function() return v[name] end)
                local shown
                if PLAIN[kind] and (type(x) == 'number' or type(x) == 'boolean' or type(x) == 'string') then shown = s(x)
                elseif PLAIN[kind] then shown = tostring(try(function() return x:ToString() end) or x)
                elseif kind == 'ObjectProperty' or kind == 'WeakObjectProperty' or kind == 'SoftObjectProperty' then shown = valid(x) and ('-> ' .. fname(x)) or 'none'
                elseif kind == 'StructProperty' and type(x) == 'userdata' then
                    local X = try(function() return x.X end)
                    local P = try(function() return x.Pitch end)
                    local uid = try(function() return x.UID end)
                    if type(X) == 'number' then shown = vec(x) elseif type(P) == 'number' then shown = rot(x) elseif uid ~= nil then shown = 'UID=' .. s(uid) end
                end
                if shown then print(string.format('  %-44s %-18s %s', name, kind, shown)) else skipped = skipped + 1 end
            end)
        end)
        print('  (' .. skipped .. ' properties not read: arrays, maps, other structs, delegates)')
    end
    local cable = try(function() return v.BP_HarnessCableComponent end)
    if valid(cable) then
        print('harness cable component: child ' .. fname(try(function() return cable.AttachedChildVehicle end)) .. ', owner ' .. fname(try(function() return cable.OwnerVehicleActor end))
            .. ', retries ' .. s(try(function() return cable.RetryCount end)) .. ' of ' .. s(try(function() return cable.MaxRetries end)) .. ', active ' .. s(try(function() return cable:IsActive() end)))
    end
end

local found = 0
for _, v in ipairs(FindAllOf('DuneVehicle') or {}) do
    if valid(v) and fname(v):sub(1, 9) ~= 'Default__' then
        local c = fname(try(function() return v:GetClass() end))
        if c:find('Transport', 1, true) or c:find('Medium', 1, true) then found = found + 1 snapshot(v) end
    end
end
return found .. ' vehicles read'
