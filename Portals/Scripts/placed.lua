-- The Portal Pillars and Arcs standing in the world: { x, y, z (a pillar's foot; an arc's top face), yaw } each. Shared by main.lua (the
-- spots the preview snaps to) and consoles.lua (the frames the consoles look for). Both pieces are placeables of the basic table's class
-- (WiseCore pieces share their base's class), told apart by their row.
--
-- RULE: check valid(o) before using any object from a property or a lookup (a method call on a null object crashes UE4SS; pcall cannot catch it).
local P = {}

P.CLASS = 'BP_BasicTable_Placeable_C'
P.ROWS = { WC_PortalPillar = 'pillar', WC_PortalArc = 'arc' }

local function call(f) local ok, v = pcall(f) if ok then return v end end
local function valid(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end

-- The kind ('pillar' or 'arc') of one of this mod's pieces, from its row; nil for anything else.
function P.kindOf(actor)
    return P.ROWS[call(function() return actor.m_BuildingType.Name:ToString() end) or '']
end

-- Every pillar and arc placed, without the build preview and the hologram, what is being dismantled and the class default.
-- `skip`: addresses of actors to leave out (the preview and its brush); `class`: the class name to look in (the preview's own, from the
-- build code; the default is the pieces' class). Returns pillars, arcs. Any height counts, negative ones too: the map's low ground lies
-- hundreds of metres under the origin (a pillar at z -16960 cm was dropped by an old floor of -1000, so no arc could find it, 2026-12-15).
function P.list(skip, class)
    local pillars, arcs = {}, {}
    for _, a in ipairs(call(function() return FindAllOf(class or P.CLASS) end) or {}) do
        local kind = valid(a) and P.kindOf(a)
        local at = kind and call(function() return a:GetAddress() end)
        local left = false
        for _, s in ipairs(skip or {}) do if s == at then left = true end end
        if kind and not left and call(function() return a:GetFName():ToString():sub(1, 9) end) ~= 'Default__'
            and call(function() return a.bActorIsBeingDestroyed end) ~= true
            and call(function() return a.m_bIsHologram end) ~= true and call(function() return a.bHidden end) ~= true then
            local l, r = call(function() return a:K2_GetActorLocation() end), call(function() return a:K2_GetActorRotation() end)
            local x, y, z = l and call(function() return l.X end), l and call(function() return l.Y end), l and call(function() return l.Z end)
            local yaw = r and call(function() return r.Yaw end)
            if type(x) == 'number' and type(y) == 'number' and type(z) == 'number' and type(yaw) == 'number' then
                local list = kind == 'arc' and arcs or pillars
                list[#list + 1] = { x = x, y = y, z = z, yaw = yaw }
            end
        end
    end
    return pillars, arcs
end

return P
