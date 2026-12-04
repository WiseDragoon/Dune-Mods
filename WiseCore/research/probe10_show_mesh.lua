-- WiseCore research: show a mesh in front of the player to see which way its front faces, and print its bounds.
-- Runtime only (a StaticMeshActor, never saved). S.showMesh = path; S.stage = 'A' to show, 'C' to remove.
-- The actor is placed 400 cm ahead of the player, its local +X pointing back at the player, so the side shown to
-- the camera is the mesh's +X side (S.showYaw degrees more: -90 shows its +Y side). S.showAhead, S.showSide: where. RULE: valid(x) before any access to x.
local stage = S.stage or 'A'
if stage == 'C' then
    local a = S.shown and StaticFindObject(S.shown)
    if valid(a) then a:K2_DestroyActor() print('removed') else print('nothing to remove') end
    S.shown = nil
    return
end
local mesh = LoadAsset(S.showMesh)
if not valid(mesh) then print('mesh not found') return end
local b = mesh:GetBoundingBox()
print(string.format('%s bounds: X %.1f..%.1f  Y %.1f..%.1f  Z %.1f..%.1f', fname(mesh), b.Min.X, b.Max.X, b.Min.Y, b.Max.Y, b.Min.Z, b.Max.Z))
local pc = FindFirstOf('DunePlayerController')
if not valid(pc) then print('no player controller') return end
local pawn = pc.Pawn
if not valid(pawn) then print('no pawn') return end
local world = pawn:GetWorld()
if not valid(world) then print('no world') return end
local l, r = pawn:K2_GetActorLocation(), pawn:K2_GetActorRotation()
local yaw = math.rad(r.Yaw)
local side = math.rad(r.Yaw + 90) -- S.showSide cm to the player's right
local at = { X = l.X + math.cos(yaw) * (S.showAhead or 400) + math.cos(side) * (S.showSide or 0),
    Y = l.Y + math.sin(yaw) * (S.showAhead or 400) + math.sin(side) * (S.showSide or 0), Z = l.Z - 88 }
local cls = StaticFindObject('/Script/Engine.StaticMeshActor')
if not valid(cls) then print('no StaticMeshActor class') return end
local a = world:SpawnActor(cls, at, { Pitch = 0, Yaw = r.Yaw + 180 + (S.showYaw or 0), Roll = 0 })
if not valid(a) then print('spawn failed') return end
S.shown = a:GetFullName():match('^%S+ (.+)$')
local c = a.StaticMeshComponent
if not valid(c) then print('no mesh component') return end
c:SetMobility(2)
c:SetCollisionEnabled(0)
c:SetStaticMesh(mesh)
print('shown at ' .. S.shown .. ', turned ' .. (S.showYaw or 0) .. ' from +X facing the player')
