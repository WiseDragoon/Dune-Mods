-- Portals research probe 45 (DevBridge, READ-ONLY): the harness state of every loaded vehicle: whether it is harnessed, its harness parent, what it is attached to, where it is, and for a
-- Carrier the cable component's child and m_HarnessedVehicleId. Uses the mod's own readers (Scripts/vehicle.lua). Written 2026-12-12 for the "tugging" report.
--   tools/bridge.sh Portals/research/probe45_harness_state.lua
local ROOT = 'Z:/home/wisedragoon/Downloads/Mods/Dune/Dune Launcher/Mods/Portals'
local V = dofile(ROOT .. '/Scripts/vehicle.lua')
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function fname(o) return valid(o) and try(function() return o:GetFName():ToString() end) or '?' end
local pc = FindFirstOf('PlayerController')
local pawn = valid(pc) and try(function() return pc:K2_GetPawn() end)
print('pawn: ' .. fname(pawn))
for _, v in ipairs(FindAllOf('DuneVehicle') or {}) do
    if valid(v) and fname(v):sub(1, 9) ~= 'Default__' then
        local l = try(function() return v:K2_GetActorLocation() end)
        local vel = try(function() return v:GetVelocity() end)
        local seated = try(function() return #v:GetSeatedCharacters() end)
        print(string.format('%-44s at %7.0f %7.0f %6.0f, speed %4.0f cm/s, seated %s: %s', fname(v), l and l.X or 0, l and l.Y or 0, l and l.Z or 0,
            vel and math.sqrt(vel.X ^ 2 + vel.Y ^ 2 + vel.Z ^ 2) or -1, tostring(seated), V.harness(v)))
        if fname(v):find('Transport', 1, true) then
            print('    cable child: ' .. tostring(V.cableChild(v)))
            local id = try(function() return v.m_HarnessedVehicleId end)
            print('    m_HarnessedVehicleId: ' .. tostring(id))
        end
    end
end
return 'done'
