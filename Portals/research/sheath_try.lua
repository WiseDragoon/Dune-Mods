-- Portals research (DevBridge): puts the Col_Sheathe_01 hologram around EVERY placed pillar that has none (the same calls as Scripts/main.lua `sheathe`),
-- or removes it again. A component added this way is not saved. Run: tools/bridge.sh Portals/research/sheath_try.lua  (MODE below)
local MODE = 'add' -- 'add' | 'remove'
local SCALE = { 0.34, 0.34, 0.437 } -- world scale; the hologram's circuit lines run from 177 to 1069 of its 1175 cm (read off a screenshot), so this puts them on the pillar's 0..384
local Z0 = -80 -- cm, the mesh's foot under the pillar's foot
local SHEATH_MESH = '/Game/DLC/B1C2/Environment/Ecolabs/Architecture/Interior/Column_Sheathe_01/Meshes/SM_DLC_B1C2_Env_Ecolab_Col_Sheathe_01.SM_DLC_B1C2_Env_Ecolab_Col_Sheathe_01'
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function nm(o) return valid(o) and try(function() return o:GetFName():ToString() end) or '?' end
local IDENTITY = { Translation = { X = 0, Y = 0, Z = 0 }, Rotation = { X = 0, Y = 0, Z = 0, W = 1 }, Scale3D = { X = 1, Y = 1, Z = 1 } }
local class = StaticFindObject('/Script/Engine.StaticMeshComponent')
local added, skipped = 0, 0
for _, actor in ipairs(FindAllOf('BP_BasicTable_Placeable_C') or {}) do
  if valid(actor) and nm(actor):sub(1, 9) ~= 'Default__' and try(function() return actor.m_BuildingType.Name:ToString() end) == 'WC_PortalPillar'
    and try(function() return actor.m_bIsHologram end) ~= true and try(function() return actor.bHidden end) ~= true then
    local parent, sheath
    for _, e in ipairs(try(function() return actor:K2_GetComponentsByClass(class) end) or {}) do
        local c = try(function() return e:get() end)
        local n = nm(valid(c) and try(function() return c.StaticMesh end))
        if n:find('Column_Stone', 1, true) then parent = c end
        if n:find('Sheathe', 1, true) then sheath = c end
    end
    if MODE == 'remove' then
        if sheath then try(function() sheath:K2_DestroyComponent(sheath) end) added = added + 1 end
    elseif sheath or not parent then skipped = skipped + 1
    else
        local mesh = LoadAsset(SHEATH_MESH)
        local c = valid(mesh) and try(function() return actor:AddComponentByClass(class, true, IDENTITY, false) end)
        if valid(c) then
            local ps = try(function() return parent:K2_GetComponentScale() end)
            local function f(x) return tonumber(tostring(x)) end
            local sx, sy, sz = f(try(function() return ps.X end)), f(try(function() return ps.Y end)), f(try(function() return ps.Z end))
            try(function() c:K2_AttachToComponent(parent, NAME_None, 0, 0, 0, false) end)
            try(function() c:SetStaticMesh(mesh) end)
            try(function() c:K2_SetRelativeLocationAndRotation({ X = 0, Y = 0, Z = Z0 / sz }, { Pitch = 0, Yaw = 0, Roll = 0 }, false, {}, false) end)
            try(function() c:SetRelativeScale3D({ X = SCALE[1] / sx, Y = SCALE[2] / sy, Z = SCALE[3] / sz }) end)
            try(function() c:SetCollisionEnabled(0) end)
            try(function() c:SetCastShadow(false) end)
            added = added + 1
        end
    end
  end
end
return MODE .. ': ' .. added .. ' pillars changed, ' .. skipped .. ' skipped'
