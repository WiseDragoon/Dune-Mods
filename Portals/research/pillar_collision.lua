-- Portals research (DevBridge, READ ONLY): what a placed pillar collides with. Lists every placed WC_PortalPillar (not the preview)
-- and, for the first one, each component's class, mesh, collision mode, profile and response to the Visibility channel (0, the one
-- a camera trace uses) and Pawn (2), and its bounds. Run with: tools/bridge.sh Portals/research/pillar_collision.lua
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function nm(o) return valid(o) and try(function() return o:GetFName():ToString() end) or '?' end
local found = {}
for _, a in ipairs(FindAllOf('BP_BasicTable_Placeable_C') or {}) do
    if valid(a) and try(function() return a:GetFName():ToString():sub(1, 9) end) ~= 'Default__'
        and try(function() return a.m_BuildingType.Name:ToString() end) == 'WC_PortalPillar' then
        local l = try(function() return a:K2_GetActorLocation() end)
        found[#found + 1] = a
        print(string.format('%s  hologram=%s hidden=%s  at %.1f %.1f %.1f', nm(a), tostring(try(function() return a.m_bIsHologram end)),
            tostring(try(function() return a.bHidden end)), l and l.X or 0, l and l.Y or 0, l and l.Z or 0))
    end
end
print('pillars (and previews) found: ' .. #found)
local a
for _, f in ipairs(found) do if try(function() return f.bHidden end) ~= true then a = f break end end
if not a then return 'none standing' end
print('inspecting ' .. nm(a))
try(function() return comps(a) end) -- prints each component
local list = try(function() return a:K2_GetComponentsByClass(StaticFindObject('/Script/Engine.PrimitiveComponent')) end)
local function inspect(i, comp)
    if not valid(comp) then return end
    local mesh = try(function() return comp.StaticMesh end)
    local prof = try(function() return comp.CollisionProfileName:ToString() end)
    print(string.format('%d %s [%s] mesh=%s collisionEnabled=%s profile=%s visibility=%s pawn=%s visible=%s', i, nm(comp),
        try(function() return comp:GetClass():GetFName():ToString() end) or '?', nm(mesh),
        tostring(try(function() return comp:GetCollisionEnabled() end)), tostring(prof),
        tostring(try(function() return comp:GetCollisionResponseToChannel(0) end)),
        tostring(try(function() return comp:GetCollisionResponseToChannel(2) end)),
        tostring(try(function() return comp:IsVisible() end))))
    local body = valid(mesh) and try(function() return mesh.BodySetup end)
    if valid(body) then
        local g = try(function() return body.AggGeom end)
        local function count(name) local arr = g and try(function() return g[name] end) return arr and try(function() return arr:GetArrayNum() end) or '?' end
        print(string.format('    bodysetup: collisionTraceFlag=%s boxes=%s spheres=%s capsules=%s convex=%s', tostring(try(function() return body.CollisionTraceFlag end)),
            tostring(count('BoxElems')), tostring(count('SphereElems')), tostring(count('SphylElems')), tostring(count('ConvexElems'))))
    else print('    bodysetup: none') end
    local sc = try(function() return comp:K2_GetComponentScale() end)
    local o = try(function() return comp.Bounds.BoxExtent end)
    local function f(v, k) local x = v and try(function() return v[k] end) return tonumber(tostring(x)) or tostring(x) end
    print('    scale ' .. tostring(f(sc, 'X')) .. ' ' .. tostring(f(sc, 'Y')) .. ' ' .. tostring(f(sc, 'Z')) .. '   extent '
        .. tostring(f(o, 'X')) .. ' ' .. tostring(f(o, 'Y')) .. ' ' .. tostring(f(o, 'Z')))
end
local n = 0
if type(list) == 'table' then
    for i, c in ipairs(list) do n = i inspect(i, try(function() return c:get() end) or c) end
elseif list ~= nil then
    list:ForEach(function(_, elem) n = n + 1 inspect(n, try(function() return elem:get() end)) end)
end
return 'done, ' .. n .. ' primitive components'
