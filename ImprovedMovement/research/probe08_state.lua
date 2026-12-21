-- Read-only: what the player is doing right now.
local pc = FindFirstOf('PlayerController')
local pawn = pc.Pawn
local move, anim = pawn.CharacterMovement, pawn.Mesh:GetAnimInstance()
local v = pawn:GetVelocity()
print('mode', move.MovementMode, move.CustomMovementMode, 'speed', math.sqrt(v.X*v.X + v.Y*v.Y + v.Z*v.Z))
local m = anim:GetCurrentActiveMontage()
print('montage', valid(m) and full(m) or 'none')
print('view target is pawn', valid(pc:GetViewTarget()) and pc:GetViewTarget():GetAddress() == pawn:GetAddress())
local p = pawn:K2_GetActorLocation()
print('at', p.X, p.Y, p.Z)
