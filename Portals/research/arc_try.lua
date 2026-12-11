-- Portals research (DevBridge): checks the arc piece's model numbers on ONE placed pillar without WiseCore: a column component set up exactly as
-- WiseCore's piece.model sets it (location, pitch -90, scale), plus the arc sheath on it, then reads their world bounds. MODE 'add' adds
-- them (and prints), 'remove' takes them away. Nothing is saved. Run: tools/bridge.sh Portals/research/arc_try.lua
local MODE = 'add'
local COL = '/Game/DLC/B1C2/Environment/Ecolabs/Architecture/Interior/Column_Stone/Meshes/SM_Env_Ecolab_Conan_Arch_Int_Column_Stone_Medium_02.SM_Env_Ecolab_Conan_Arch_Int_Column_Stone_Medium_02'
local SHE = '/Game/DLC/B1C2/Environment/Ecolabs/Architecture/Interior/Column_Sheathe_01/Meshes/SM_DLC_B1C2_Env_Ecolab_Col_Sheathe_01.SM_DLC_B1C2_Env_Ecolab_Col_Sheathe_01'
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function f1(x) return tonumber(tostring(x)) end
local IDENTITY = { Translation = { X = 0, Y = 0, Z = 0 }, Rotation = { X = 0, Y = 0, Z = 0, W = 1 }, Scale3D = { X = 1, Y = 1, Z = 1 } }
local class = StaticFindObject('/Script/Engine.StaticMeshComponent')
local out = {}
-- add mode puts the arc on the HIGHEST placed pillar (the top of a stack: an arc hangs on stack tops)
local topZ = -math.huge
for _, actor in ipairs(FindAllOf('BP_BasicTable_Placeable_C') or {}) do
    if valid(actor) and try(function() return actor:GetFName():ToString():sub(1, 9) end) ~= 'Default__' and try(function() return actor.m_BuildingType.Name:ToString() end) == 'WC_PortalPillar'
        and try(function() return actor.m_bIsHologram end) ~= true and try(function() return actor.bHidden end) ~= true then
        local l = try(function() return actor:K2_GetActorLocation() end)
        local z = l and f1(l.Z)
        if z and z > topZ then topZ = z end
    end
end
local function bounds(c, label, o)
    local b = try(function() return c.Bounds end)
    local ox, oy, oz = f1(try(function() return b.Origin.X end)), f1(try(function() return b.Origin.Y end)), f1(try(function() return b.Origin.Z end))
    local ex, ey, ez = f1(try(function() return b.BoxExtent.X end)), f1(try(function() return b.BoxExtent.Y end)), f1(try(function() return b.BoxExtent.Z end))
    if ox and ex then
        out[#out + 1] = string.format('%s: x %.1f..%.1f  y %.1f..%.1f  z %.1f..%.1f (relative to the pillar foot %.1f, %.1f, %.1f)', label,
            ox - ex - o.x, ox + ex - o.x, oy - ey - o.y, oy + ey - o.y, oz - ez - o.z, oz + ez - o.z, o.x, o.y, o.z)
    else out[#out + 1] = label .. ': no bounds' end
end
for _, actor in ipairs(FindAllOf('BP_BasicTable_Placeable_C') or {}) do
    if valid(actor) and try(function() return actor:GetFName():ToString():sub(1, 9) end) ~= 'Default__' and try(function() return actor.m_BuildingType.Name:ToString() end) == 'WC_PortalPillar'
        and try(function() return actor.m_bIsHologram end) ~= true and try(function() return actor.bHidden end) ~= true then
        local l, r = try(function() return actor:K2_GetActorLocation() end), try(function() return actor:K2_GetActorRotation() end)
        local o = { x = f1(l.X), y = f1(l.Y), z = f1(l.Z) }
        if MODE == 'add' and o.z < topZ - 1 then goto continue end
        local yaw = f1(r.Yaw)
        local comps = try(function() return actor:K2_GetComponentsByClass(class) end) or {}
        if MODE == 'remove' then
            -- the mock: a column component turned pitch -90, and the sheath attached to it (the Rename above does not stick)
            local n = 0
            for _, e in ipairs(comps) do
                local c = try(function() return e:get() end)
                local pitch = valid(c) and f1(try(function() return c.RelativeRotation.Pitch end))
                if pitch and math.abs(pitch + 90) < 1 then
                    for _, e2 in ipairs(comps) do
                        local k = try(function() return e2:get() end)
                        if valid(k) and k ~= c and try(function() return k.AttachParent:GetAddress() end) == try(function() return c:GetAddress() end) then
                            try(function() k:K2_DestroyComponent(k) end) n = n + 1
                        end
                    end
                    try(function() c:K2_DestroyComponent(c) end) n = n + 1
                end
            end
            if n > 0 then out[#out + 1] = 'removed ' .. n end
        else
        out[#out + 1] = string.format('pillar at %.1f, %.1f, %.1f yaw %.1f', o.x, o.y, o.z, yaw)
        local root = try(function() return actor.RootComponent end)
        local colMesh, sheMesh = LoadAsset(COL), LoadAsset(SHE)
        local col = try(function() return actor:AddComponentByClass(class, true, IDENTITY, false) end)
        if valid(col) and valid(colMesh) and valid(root) then
            try(function() col:K2_AttachToComponent(root, NAME_None, 0, 0, 0, false) end)
            try(function() col:SetStaticMesh(colMesh) end)
            -- the piece frame: the arc's middle 256 cm from the pillar axis along the pillar's +X, at the stack's top (384), the arc's TOP face 1.1 cm over it (level with the pillar's top, 0.5 cm over); the model's own numbers on top of it
            try(function() col:K2_SetRelativeLocationAndRotation({ X = 256 - 255.5, Y = 0, Z = 384 - 59.1 }, { Pitch = -90, Yaw = 0, Roll = 0 }, false, {}, false) end)
            try(function() col:SetRelativeScale3D({ X = 1.1, Y = 1.1, Z = 1.0041 }) end)
            try(function() col:SetCollisionEnabled(0) end)
            bounds(col, 'arc column', o)
            local she = valid(sheMesh) and try(function() return actor:AddComponentByClass(class, true, IDENTITY, false) end)
            if valid(she) then
                try(function() she:K2_AttachToComponent(col, NAME_None, 0, 0, 0, false) end)
                try(function() she:SetStaticMesh(sheMesh) end)
                try(function() she:K2_SetRelativeLocationAndRotation({ X = 0, Y = 0, Z = -105.8 / 1.0041 }, { Pitch = 0, Yaw = 0, Roll = 0 }, false, {}, false) end)
                try(function() she:SetRelativeScale3D({ X = 0.34 / 1.1, Y = 0.34 / 1.1, Z = 0.581 / 1.0041 }) end)
                try(function() she:SetCollisionEnabled(0) end)
                try(function() she:SetCastShadow(false) end)
                bounds(she, 'arc sheath', o)
            end
        else out[#out + 1] = 'could not add the column' end
        break
        end
    end
    ::continue::
end

return table.concat(out, '\n')
