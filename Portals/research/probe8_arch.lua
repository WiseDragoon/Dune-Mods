-- Portals research probe 8 (DevBridge, READS ONLY): the game's own "Arch" piece (group Arch: Watershippers_Arch_01), the
-- nearest thing to our arc.   tools/bridge.sh Portals/research/probe8_arch.lua
-- Prints the mesh box, the group row's plain fields and tiers, how many arches stand in the world and where each stands
-- relative to the pillars near it. RULE: IsValid() before any method call.
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function fname(o) return valid(o) and try(function() return o:GetFName():ToString() end) or '?' end
local dt = StaticFindObject('/Game/Dune/Systems/Building/Data/CDT_BuildingData.CDT_BuildingData')
local groups = StaticFindObject('/Game/Dune/Systems/Building/Data/CDT_BuildableGroupData.CDT_BuildableGroupData')
local ksl = StaticFindObject('/Script/Engine.Default__KismetSystemLibrary')
if not (valid(dt) and valid(groups) and valid(ksl)) then return 'tables not found' end
local row = try(function() return dt:FindRow('Watershippers_Arch_01') end)
if not row then return 'no row Watershippers_Arch_01' end
print('m_bIsPillar ' .. tostring(try(function() return row.m_bIsPillar end)) .. '  m_bIsFoundation ' .. tostring(try(function() return row.m_bIsFoundation end))
    .. '  group ' .. tostring(try(function() return row.m_BuildableGroupType.Name:ToString() end))
    .. '  tier ' .. tostring(try(function() return row.m_BuildableTier.Name:ToString() end))
    .. '  faction ' .. tostring(try(function() return row.m_BuildableFaction.Name:ToString() end))
    .. '  name ' .. tostring(try(function() return row.m_DisplayName:ToString() end)))
local path = try(function() return ksl:Conv_SoftObjectReferenceToString(row.m_StaticMesh):ToString() end)
print('mesh ' .. tostring(path))
local mesh = path and try(function() return LoadAsset(path) end)
if valid(mesh) then
    local b = try(function() return mesh:GetBoundingBox() end)
    if b then print(string.format('box %.1f %.1f %.1f .. %.1f %.1f %.1f', b.Min.X, b.Min.Y, b.Min.Z, b.Max.X, b.Max.Y, b.Max.Z)) end
    local n = 0
    pcall(function() mesh.Sockets:ForEach(function() n = n + 1 end) end)
    print('sockets ' .. n .. ', collision trace flag ' .. tostring(try(function() return mesh.BodySetup.CollisionTraceFlag end)))
end
local g = try(function() return groups:FindRow('Arch') end)
if g then
    print('group Arch:')
    pcall(function()
        g.m_BuildableTierData:ForEach(function(k, v)
            local costs = {}
            pcall(function() v:get().m_PlacementCosts:ForEach(function(ik, iv) costs[#costs + 1] = ik:get().Name:ToString() .. ' ' .. tostring(iv:get()) end) end)
            print('  tier ' .. k:get().Name:ToString() .. ': ' .. table.concat(costs, ', '))
        end)
    end)
    print('  ignored groups: ' .. tostring(try(function() return #g.m_IgnoreBuildableGroups end)))
    local names = {}
    pcall(function() g.m_IgnoreBuildableGroups:ForEach(function(_, e) names[#names + 1] = e:get().Name:ToString() end) end)
    print('  ' .. table.concat(names, ' '))
end
-- built arches
local meshName = path and path:match('[^/.]+$')
local found = 0
for _, c in ipairs(FindAllOf('DuneInstancedBuildingComponent') or {}) do
    if valid(c) and meshName and try(function() return c.StaticMesh:GetFName():ToString() end) == meshName then
        local n = try(function() return c:GetInstanceCount() end) or 0
        for i = 0, n - 1 do
            local t = {}
            if try(function() return c:GetInstanceTransform(i, t, true) end) and t.Translation then
                found = found + 1
                if found <= 12 then
                    local r = t.Rotation
                    print(string.format('built arch at %.0f %.0f %.0f', t.Translation.X, t.Translation.Y, t.Translation.Z))
                end
            end
        end
    end
end
return 'arches built: ' .. found
