-- One jump press on the spot, injected into the game's own jump action, to see that injection works. Logs the
-- highest the capsule got after 1.5 s into S.jumpTop.
local pc = FindFirstOf('PlayerController')
local pawn = pc.Pawn
local sub = FindFirstOf('DunePlayerInputSubsystem')
local jump = StaticFindObject('/Game/Dune/Input/HumanoidMovement/IA_Jump.IA_Jump')
if not (valid(pawn) and valid(sub) and valid(jump)) then return 'missing' end
local z0 = pawn:K2_GetActorLocation().Z
S.jumpTop = 0
local t0 = os.clock()
local function tick()
    local p = FindFirstOf('PlayerController').Pawn
    if not valid(p) then return end
    S.jumpTop = math.max(S.jumpTop, p:K2_GetActorLocation().Z - z0)
    if os.clock() - t0 < 1.5 then ExecuteInGameThreadWithDelay(1, tick) end
end
sub:InjectInputVectorForAction(jump, { X = 1, Y = 0, Z = 0 }, {}, {})
tick()
return 'pressed'
