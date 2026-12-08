-- Research (DevBridge), 2026-12-08, SPAWNS temporary non-colliding StaticMeshActors (gone on a world reload): the three MotorCrane
-- meshes assembled in front of the player, to find how they fit (the Vehicle Service piece). Header:
--   local MODE = 'show' | 'clear'
--   local A = { dist = 330 (cm from you to the base's middle), scale = 0.75 (every part and offset), yaw = 0 (crane turn, degrees added to the player's facing),
--               arm = { x, y, z, yaw }  (cm, in the crane's own frame; the arm mesh's pivot goes there),
--               claws = { x, y, z, yaw } (the claws mesh's pivot) }
--   props = { { 'tools_c' | 'tools_d' | 'toolbox', x, y, yaw }, ... }: extra props on the floor (real cm, NOT scaled), the middle of the mesh's bounds at
--     (x, y) in the crane's frame (+X = the arm's short end), turned yaw degrees from the crane's +X; floor = the crane's z;
--   keep = true: stay exactly where the last crane stood (same spot and turn: the compass shifts below mean the same as in the user's view);
--   move = { north = cm, east = cm, up = cm }: shift the arm AND the claws in the WORLD (real cm at the preview's scale); N = +X, E = +Y (checked
--   against the game compass 2026-12-08), converted to the crane's frame. The printed arm/claws offsets are the new absolute values.
-- The crane's own frame: the base's pivot (bottom middle) is 0,0,0; +X forward. Tracks the actors it made in crane_actors.txt.
local FILE = 'Z:/tmp/claude-1000/s/241320453777/scratchpad/crane_actors.txt'
local P = '/Game/Dune/Environment/Props/Neut/MotorCrane/Meshes/'
local MESH = { base = 'SM_Env_Prop_Neut_MotorCrane_Base_01', arm = 'SM_Env_Prop_Neut_MotorCrane_Actuator_01', claws = 'SM_Env_Prop_Neut_MotorCrane_Claws_01' }
local PROPS = { -- the user's extra props from picked.txt (2026-12-08), spawned at their own size
    tools_c = '/Game/Dune/Environment/Props/Neut/MechanicalToolKit/Meshes/SM_Env_Props_Neut_Tools_Mechanical_Sets_01_c.SM_Env_Props_Neut_Tools_Mechanical_Sets_01_c',
    tools_d = '/Game/Dune/Environment/Props/Neut/MechanicalToolKit/Meshes/SM_Env_Props_Neut_Tools_Mechanical_Sets_01_d.SM_Env_Props_Neut_Tools_Mechanical_Sets_01_d',
    toolbox = '/Game/DLC/MTX/Environment/Props/Neut/DesertMechanicSet/Meshes/SM_MTX_Env_Prop_Neut_DesertMechanicSet_Toolbox.SM_MTX_Env_Prop_Neut_DesertMechanicSet_Toolbox',
}
local pc = FindFirstOf('PlayerController')
local pawn = pc and pc:K2_GetPawn()
if not (pawn and pawn:IsValid()) then return 'no pawn' end
local out = {}
local keepAt
if A.keep then
    local f0 = io.open(FILE, 'r')
    local first = f0 and f0:read('l')
    if f0 then f0:close() end
    local b = first and StaticFindObject(first)
    if b and b:IsValid() then
        local l, r = b:K2_GetActorLocation(), b:K2_GetActorRotation()
        keepAt = { l.X, l.Y, l.Z, r.Yaw }
    else
        return 'keep: the last crane is gone (world reloaded?): run again without keep'
    end
end
local f = io.open(FILE, 'r')
if f then
    for line in f:lines() do
        local a = StaticFindObject(line)
        if a and a:IsValid() then pcall(function() a:K2_DestroyActor() end) out[#out + 1] = 'removed ' .. line:match('([^.]+)$') end
    end
    f:close()
    io.open(FILE, 'w'):close()
end
if MODE == 'clear' then return table.concat(out, '\n') .. '\ncleared' end
local world = pawn:GetWorld()
local loc, rot = pawn:K2_GetActorLocation(), pawn:K2_GetActorRotation()
local face = math.rad(rot.Yaw)
local ox, oy, oz = loc.X + math.cos(face) * A.dist, loc.Y + math.sin(face) * A.dist, loc.Z - 90
local yaw = rot.Yaw + (A.yaw or 0)
if keepAt then ox, oy, oz, yaw = keepAt[1], keepAt[2], keepAt[3], keepAt[4] end
local c, s = math.cos(math.rad(yaw)), math.sin(math.rad(yaw))
local S = A.scale or 1
local arm, claws = { table.unpack(A.arm) }, { table.unpack(A.claws) }
if A.move then
    local wx, wy, wz = A.move.north or 0, A.move.east or 0, A.move.up or 0
    local du, dv, dw = (c * wx + s * wy) / S, (-s * wx + c * wy) / S, wz / S
    for _, part in ipairs({ arm, claws }) do part[1], part[2], part[3] = part[1] + du, part[2] + dv, part[3] + dw end
end
local parts = { base = { 0, 0, 0, 0 }, arm = arm, claws = claws }
local made = {}
for _, which in ipairs({ 'base', 'arm', 'claws' }) do
    local p = parts[which]
    local path = P .. MESH[which] .. '.' .. MESH[which]
    local mesh = StaticFindObject(path)
    if not (mesh and mesh:IsValid()) then mesh = LoadAsset(path) end
    local a = world:SpawnActor(StaticFindObject('/Script/Engine.StaticMeshActor'),
        { X = ox + (c * p[1] - s * p[2]) * S, Y = oy + (s * p[1] + c * p[2]) * S, Z = oz + p[3] * S }, { Pitch = 0, Yaw = yaw + (p[4] or 0), Roll = 0 })
    local comp = a.StaticMeshComponent
    comp:SetMobility(2)
    a:SetActorEnableCollision(false)
    a:SetActorScale3D({ X = S, Y = S, Z = S })
    comp:SetStaticMesh(mesh)
    made[#made + 1] = a:GetFullName():match('^%S+ (.+)$')
    out[#out + 1] = string.format('%-5s at (%.2f, %.2f, %.2f) yaw %.0f', which, p[1], p[2], p[3], p[4] or 0)
end
local function spawnProp(name, x, y, turn)
    local path = PROPS[name]
    local mesh = path and StaticFindObject(path)
    if path and not (mesh and mesh:IsValid()) then
        local ok, m = pcall(function() return LoadAsset(path) end)
        mesh = ok and m or nil
    end
    if not (mesh and mesh:IsValid()) then out[#out + 1] = tostring(name) .. ': not loaded' return end
    local b = mesh:GetBoundingBox()
    local cx, cy = (b.Min.X + b.Max.X) / 2, (b.Min.Y + b.Max.Y) / 2
    local ty = yaw + turn
    local tc, ts = math.cos(math.rad(ty)), math.sin(math.rad(ty))
    -- the bounds' middle goes at (x, y) in the crane's frame: the pivot is put back by the middle's own offset, turned
    local px = ox + (c * x - s * y) - (tc * cx - ts * cy)
    local py = oy + (s * x + c * y) - (ts * cx + tc * cy)
    local a = world:SpawnActor(StaticFindObject('/Script/Engine.StaticMeshActor'), { X = px, Y = py, Z = oz - b.Min.Z }, { Pitch = 0, Yaw = ty, Roll = 0 })
    a.StaticMeshComponent:SetMobility(2)
    a:SetActorEnableCollision(false)
    a.StaticMeshComponent:SetStaticMesh(mesh)
    made[#made + 1] = a:GetFullName():match('^%S+ (.+)$')
    out[#out + 1] = string.format('%-7s middle at (%.0f, %.0f) turn %.0f; mesh %.0f x %.0f x %.0f cm, pivot offset (%.0f, %.0f, %.0f)', name, x, y, turn,
        b.Max.X - b.Min.X, b.Max.Y - b.Min.Y, b.Max.Z - b.Min.Z, cx, cy, b.Min.Z)
end
for _, pr in ipairs(A.props or {}) do spawnProp(pr[1], pr[2], pr[3], pr[4] or 0) end
local fw = io.open(FILE, 'w')
for _, p in ipairs(made) do fw:write(p, '\n') end
fw:close()
out[#out + 1] = string.format('crane origin (%.1f, %.1f, %.1f), yaw %.2f, scale %.2f%s', ox, oy, oz, yaw, S, keepAt and ' (kept)' or (': ' .. A.dist .. ' cm in front of you'))
return table.concat(out, '\n')
