-- Research (DevBridge), 2026-12-08, WRITES the placed Vehicle Service Crane's extra parts: lists the components that show the crane's arm, claws and props with their
-- collision state, and (SET = true) makes them solid with the model's collision profile, as the mod's craneComponent does for new ones. Header: local SET = true | false
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local game = dofile(ROOT .. 'game.lua')
if not game.init(N) then return 'init failed' end
local out = {}
for _, crane in ipairs(game.cranes()) do
    local a = crane.actor
    local model = a.SM_Base
    local profile = model:GetCollisionProfileName()
    out[#out + 1] = 'crane ' .. a:GetFName():ToString() .. ', model profile ' .. profile:ToString()
    for _, e in ipairs(a:K2_GetComponentsByClass(StaticFindObject('/Script/Engine.StaticMeshComponent')) or {}) do
        local c = e:get()
        local m = c.StaticMesh
        if m and m:IsValid() then
            local mesh = m:GetFName():ToString()
            -- the `_MD` companions (meshes the game or WiseCore adds beside each part) stay as they are: non-colliding
            if (mesh:find('MotorCrane') or mesh:find('Tools_Mechanical') or mesh:find('DesertMechanicSet')) and not mesh:find('_MD$') then
                local before = c:GetCollisionEnabled()
                if SET then
                    c:SetCollisionProfileName(profile, true)
                    c:SetCollisionEnabled(3)
                end
                out[#out + 1] = string.format('  %-48s collision %s -> %s, profile %s', mesh, tostring(before), tostring(c:GetCollisionEnabled()), c:GetCollisionProfileName():ToString())
            end
        end
    end
end
if #out == 0 then return 'no placed crane found' end
return table.concat(out, '\n')
