-- Research probe (DevBridge, reads only), 2026-12-08: bounds of the three MotorCrane static meshes (the Vehicle Service piece),
-- in the mesh's own space (pivot = 0,0,0), loaded the way the Model Viewer loads them. Bounds first, sockets only when SOCKETS is true.
local P = '/Game/Dune/Environment/Props/Neut/MotorCrane/Meshes/'
local names = { 'SM_Env_Prop_Neut_MotorCrane_Base_01', 'SM_Env_Prop_Neut_MotorCrane_Actuator_01', 'SM_Env_Prop_Neut_MotorCrane_Claws_01' }
local out = {}
for _, n in ipairs(names) do
    local path = P .. n .. '.' .. n
    local mesh = StaticFindObject(path)
    if not (mesh and mesh:IsValid()) then
        local ok, a = pcall(function() return LoadAsset(path) end)
        mesh = ok and a or nil
    end
    if not (mesh and mesh:IsValid()) then out[#out + 1] = n .. ': not loaded'
    else
        local ok, b = pcall(function() return mesh:GetBoundingBox() end)
        if ok and b and b.Min then
            out[#out + 1] = string.format('%s: min (%.0f, %.0f, %.0f) max (%.0f, %.0f, %.0f)  size %.0f x %.0f x %.0f cm', n:gsub('SM_Env_Prop_Neut_', ''),
                b.Min.X, b.Min.Y, b.Min.Z, b.Max.X, b.Max.Y, b.Max.Z, b.Max.X - b.Min.X, b.Max.Y - b.Min.Y, b.Max.Z - b.Min.Z)
        else out[#out + 1] = n .. ': no bounds' end
        if SOCKETS then
            local okS, socks = pcall(function() return mesh.Sockets end)
            if okS and socks then
                for i = 1, socks:GetArrayNum() do
                    local s = socks[i]
                    local okN, line = pcall(function()
                        return string.format('    socket %s at (%.1f, %.1f, %.1f) rot (%.1f, %.1f, %.1f)', s.SocketName:ToString(),
                            s.RelativeLocation.X, s.RelativeLocation.Y, s.RelativeLocation.Z, s.RelativeRotation.Pitch, s.RelativeRotation.Yaw, s.RelativeRotation.Roll)
                    end)
                    out[#out + 1] = okN and line or '    socket ?'
                end
                out[#out + 1] = '    sockets: ' .. socks:GetArrayNum()
            else out[#out + 1] = '    sockets unreadable' end
        end
    end
end
return table.concat(out, '\n')
