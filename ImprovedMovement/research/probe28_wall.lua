-- Read-only: what a wall kick has to work with. The player's jump and falling values, whether the suspensor belt is on,
-- the keys bound to jump, and the walls ahead of and behind the character (traced as the mod traces).
local world = dofile('Z:/home/wisedragoon/Git/dune-mods/.claude/worktrees/admiring-tereshkova-ee6b54/ImprovedMovement/Scripts/world.lua')

local pc = FindFirstOf('DunePlayerController')
if not valid(pc) then return 'no player' end
local pawn = pc.Pawn
if not valid(pawn) or not valid(pawn.CharacterMovement) or not valid(pawn.CapsuleComponent) then return 'no pawn' end
local move = pawn.CharacterMovement
local out = {}
local function say(...) out[#out + 1] = table.concat({ ... }, ' ') end

local at, yaw = pawn:K2_GetActorLocation(), pawn:K2_GetActorRotation().Yaw
local half = pawn.CapsuleComponent:GetScaledCapsuleHalfHeight()
say(string.format('at %.0f %.0f %.0f yaw %.0f view %.0f mode %d/%d half %.0f radius %.0f', at.X, at.Y, at.Z, yaw,
    pc:GetControlRotation().Yaw, move.MovementMode, move.CustomMovementMode, half,
    pawn.CapsuleComponent:GetScaledCapsuleRadius()))
for _, n in ipairs({ 'JumpZVelocity', 'GravityScale', 'AirControl', 'AirControlBoostMultiplier', 'AirControlBoostVelocityThreshold',
    'FallingLateralFriction', 'BrakingDecelerationFalling', 'MaxWalkSpeed', 'MaxAcceleration', 'bOrientRotationToMovement',
    'bUseControllerDesiredRotation' }) do
    say(n, tostring(move[n]))
end
for _, n in ipairs({ 'JumpMaxCount', 'JumpMaxHoldTime', 'JumpCurrentCount', 'bUseControllerRotationYaw' }) do say(n, tostring(pawn[n])) end
say('belt', tostring(move:IsUsingSuspensorBelt()), 'suspending', tostring(move:IsSuspending()))

local sub = FindFirstOf('DunePlayerInputSubsystem')
local jump = StaticFindObject('/Game/Dune/Input/HumanoidMovement/IA_Jump.IA_Jump')
if valid(sub) and valid(jump) then
    for _, key in ipairs(sub:QueryKeysMappedToAction(jump)) do say('jump key', key:get().KeyName:ToString()) end
end

for name, turn in pairs({ ahead = 0, behind = 180 }) do
    local seen = world(pawn, { x = at.X, y = at.Y, z = at.Z }, half, yaw + turn)
    local low, high = seen.front(50, 180, 2000), seen.front(250, 330, 2000)
    say(name, 'body', tostring(low and math.floor(low)), 'high', tostring(high and math.floor(high)))
end
return table.concat(out, '\n')
