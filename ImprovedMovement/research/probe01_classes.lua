-- Read-only: the player's controller, pawn, movement component, mesh and anim instance classes.
local pc = FindFirstOf('PlayerController')
if not valid(pc) then return 'no player controller' end
local pawn = pc.Pawn
if not valid(pawn) then return 'no pawn' end
local function chain(label, obj)
    local c, i = obj:GetClass(), 0
    print(label, full(obj))
    while valid(c) and i < 10 do
        print('    ', full(c))
        c, i = c:GetSuperStruct(), i + 1
    end
end
chain('controller', pc)
chain('pawn', pawn)
local move = pawn.CharacterMovement
if valid(move) then
    chain('movement', move)
    print('mode', move.MovementMode, 'custom', move.CustomMovementMode)
end
local mesh = pawn.Mesh
if valid(mesh) then
    chain('mesh', mesh)
    local anim = mesh:GetAnimInstance()
    if valid(anim) then chain('anim instance', anim) else print('no anim instance') end
end
local cap = pawn.CapsuleComponent
if valid(cap) then print('capsule radius', cap:GetScaledCapsuleRadius(), 'half height', cap:GetScaledCapsuleHalfHeight()) end
local p = pawn:K2_GetActorLocation()
print('at', p.X, p.Y, p.Z)
