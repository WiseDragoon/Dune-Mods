-- Portals research probe 2 (DevBridge, READS ONLY apart from loading the assets): the models of the portal. For each:
-- its box (cm, around its pivot), its slots, and for the slot materials their parent chain and every vector, scalar and
-- texture parameter name (the pentashield's colour name is what the red / green switch needs).
--   tools/bridge.sh Portals/research/probe2_meshes.lua
-- The meshes are the user's picks in the Model Viewer (picked.txt); the Atreides Center Column's own height is needed
-- to scale the pillar, and it is a building piece (not a mesh path we know): the probe lists meshes of loaded building
-- components whose name has "Column" with their boxes.
local MESHES = {
    '/Game/DLC/B1C2/Environment/Ecolabs/Architecture/Interior/Column_Stone/Meshes/SM_Env_Ecolab_Conan_Arch_Int_Column_Stone_Medium_02.SM_Env_Ecolab_Conan_Arch_Int_Column_Stone_Medium_02',
    '/Game/DLC/B1C2/Environment/Props/Ecolab/HandScannerConsole/Meshes/SM_DLC_B1C2_Env_Prop_ForgotEco_HandscannerConsole.SM_DLC_B1C2_Env_Prop_ForgotEco_HandscannerConsole',
    '/Game/DLC/B1C2/Environment/Ecolabs/Architecture/Interior/Column_Sheathe_01/Meshes/SM_DLC_B1C2_Env_Ecolab_Col_Sheathe_01.SM_DLC_B1C2_Env_Ecolab_Col_Sheathe_01',
    '/Game/Dune/Effects/Abilities/Pentashield/SM_ComBarrier.SM_ComBarrier',
}

local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function name(o) return valid(o) and try(function() return o:GetFullName() end) or tostring(o) end

local function params(mi, indent)
    local depth = 0
    while valid(mi) and depth < 6 do
        print(indent .. 'material ' .. name(mi))
        for _, kind in ipairs({ 'VectorParameterValues', 'ScalarParameterValues', 'TextureParameterValues' }) do
            local arr = try(function() return mi[kind] end)
            if arr and type(arr) == 'userdata' then
                pcall(function()
                    arr:ForEach(function(_, e)
                        local v = e:get()
                        local pname = try(function() return v.ParameterInfo.Name:ToString() end) or '?'
                        local val = ''
                        if kind == 'VectorParameterValues' then
                            local c = v.ParameterValue
                            val = string.format('%.3f %.3f %.3f %.3f', c.R, c.G, c.B, c.A)
                        elseif kind == 'ScalarParameterValues' then
                            val = tostring(v.ParameterValue)
                        else
                            val = name(v.ParameterValue)
                        end
                        print(string.format('%s  %-7s %-28s %s', indent, kind:sub(1, 6), pname, val))
                    end)
                end)
            end
        end
        local parent = try(function() return mi.Parent end)
        if not valid(parent) or parent == mi then break end
        mi = parent
        depth = depth + 1
    end
end

for _, path in ipairs(MESHES) do
    print('== ' .. path:match('[^/]+$'))
    local mesh = try(function() return LoadAsset(path) end)
    if not valid(mesh) then
        print('  does not load')
    else
        local box = try(function() return mesh:GetBoundingBox() end)
        if box then
            print(string.format('  box  min %.1f %.1f %.1f   max %.1f %.1f %.1f', box.Min.X, box.Min.Y, box.Min.Z, box.Max.X, box.Max.Y, box.Max.Z))
        end
        local mats = try(function() return mesh.StaticMaterials end)
        local n = 0
        if mats then
            pcall(function()
                mats:ForEach(function(i, e)
                    n = n + 1
                    local m = e:get()
                    print(string.format('  slot %d  %s', i - 1, try(function() return m.MaterialSlotName:ToString() end) or '?'))
                    params(try(function() return m.MaterialInterface end), '    ')
                end)
            end)
        end
        local sockets = try(function() return mesh.Sockets end)
        local ns = 0
        if sockets then pcall(function() sockets:ForEach(function() ns = ns + 1 end) end) end
        print('  slots ' .. n .. ', sockets ' .. ns)
        print('  collision trace flag ' .. tostring(try(function() return mesh.BodySetup.CollisionTraceFlag end)))
    end
end

print('== meshes of loaded building pieces with Column in the name (the Atreides Center Column among them)')
local seen, out = {}, {}
for _, comp in ipairs(FindAllOf('DuneInstancedBuildingComponent') or {}) do
    if valid(comp) then
        local mesh = try(function() return comp.StaticMesh end)
        local n = valid(mesh) and try(function() return mesh:GetFName():ToString() end)
        if n and n:lower():find('column', 1, true) and not seen[n] then
            seen[n] = true
            local box = try(function() return mesh:GetBoundingBox() end)
            out[#out + 1] = string.format('%-70s %s', n, box and string.format('%.0f x %.0f x %.0f  (z %.0f..%.0f)',
                box.Max.X - box.Min.X, box.Max.Y - box.Min.Y, box.Max.Z - box.Min.Z, box.Min.Z, box.Max.Z) or '?')
        end
    end
end
table.sort(out)
for _, l in ipairs(out) do print(l) end
return 'done'
