-- Offline test of Scripts/main.lua and Scripts/world.lua against a fake UE4SS: the run at a railing presses the game's
-- jump, plays the clip once in the air with root motion ignored, and puts everything back on landing.
-- Run from the repository root: lua5.4 ImprovedMovement/tests/main_test.lua
local boxesWorld = dofile('ImprovedMovement/tests/fake_world.lua')
local passed = 0
local function check(cond, what)
    if not cond then error('FAILED: ' .. what, 2) end
    passed = passed + 1
end

local now, logs, loop = 0, {}, nil
os.clock = function() return now end
print = function(s) logs[#logs + 1] = s end
function LoopInGameThreadWithDelay(_, fn) loop = fn return 7 end
function CancelDelayedAction(h) check(h == 7, 'the loop is cancelled by its handle') loop = nil end
function FName(s) return s end
local function object(t) t = t or {} t.IsValid = function() return true end return t end

local played, stopped, pressed = {}, 0, 0
local anim = object({ RootMotionMode = 3 })
function anim:SetRootMotionMode(v) self.RootMotionMode = v end
function anim:PlaySlotAnimationAsDynamicMontage(asset, slot) played[#played + 1] = { slot = slot, mode = self.RootMotionMode, asset = asset } end
function anim:StopSlotAnimation() stopped = stopped + 1 end
local move = object({ MovementMode = 1, Velocity = { X = 485, Y = 0, Z = 0 }, JumpZVelocity = 642, GravityScale = 1.75, push = { X = 2048, Y = 0, Z = 0 } })
function move:GetCurrentAcceleration() return self.push end
local capsule = object()
function capsule:GetScaledCapsuleRadius() return 36 end
function capsule:GetScaledCapsuleHalfHeight() return 92 end
local pawn = object({ CharacterMovement = move, CapsuleComponent = capsule, yaw = 0, bIsCrouched = false,
    Mesh = object({ GetAnimInstance = function() return anim end }) })
function pawn:IsA() return true end
function pawn:K2_GetActorLocation() return { X = 0, Y = 0, Z = self.z or 92 } end
function pawn:K2_GetActorRotation() return { Yaw = self.yaw } end

local railing = 130
local kismet = object()
function kismet:BoxTraceSingleByProfile(_, from, to, half, _, profile, _, _, _, hit)
    check(profile == 'Pawn', 'traced as what stops a character')
    local d = boxesWorld({ { railing, railing + 15, 0, 108 } }).front(from.Z - half.Z, from.Z + half.Z, to.X)
    if d then hit.Distance = d - 1 return true end
    return false
end
function kismet:LineTraceSingleByProfile(_, from, to, _, _, _, _, hit)
    local z = boxesWorld({ { railing, railing + 15, 0, 108 } }).top(from.X, from.Z, to.Z)
    if z then hit.Distance = from.Z - z return true end
    return false
end

local objects = {
    ['/Script/Engine.Default__KismetSystemLibrary'] = kismet,
    ['/Script/DuneSandbox.DunePlayerCharacter'] = object(),
    ['/Game/Dune/Input/HumanoidMovement/IA_Jump.IA_Jump'] = object(),
    ['/Map.Map:Level.Controller'] = object({ Pawn = pawn }),
}
local loaded
function LoadAsset(path) loaded = path objects[path] = object() end
function StaticFindObject(path) return objects[path] end
local input = object({ InjectInputVectorForAction = function() pressed = pressed + 1 end })
function FindFirstOf(class)
    if class == 'DunePlayerInputSubsystem' then return input end
    local pc = objects['/Map.Map:Level.Controller']
    pc.GetFullName = function() return 'DunePlayerController /Map.Map:Level.Controller' end
    return pc
end

_G.ImprovedMovementApp = nil
dofile('ImprovedMovement/Scripts/main.lua')
local function tick(seconds) now = now + (seconds or 0.016) loop() end
local function errored() for _, l in ipairs(logs) do if l:find('error') then return l end end return 'none' end

pawn.yaw = 90 tick(1)
check(pressed == 0, 'running sideways or backwards does not vault')
pawn.yaw = 0 move.push = { X = 0, Y = 0, Z = 0 } tick()
check(pressed == 0, 'sliding to a stop does not vault')
move.push = { X = 2048, Y = 0, Z = 0 } pawn.bIsCrouched = true tick()
check(pressed == 0, 'crouched does not vault')
pawn.bIsCrouched = false tick()
check(errored() == 'none', 'no errors: ' .. errored())
check(pressed == 1 and #played == 0, 'jump is pressed, the clip waits for take-off')
tick()
check(pressed == 2, 'jump is held for a moment')
move.MovementMode = 3 tick()
check(#played == 1 and played[1].slot == 'FullBody' and played[1].mode == 1, 'the clip plays with root motion ignored')
check(loaded and loaded:find('Mantle_Up_01', 1, true), 'the clip is loaded when it was not there')
tick(0.3) tick(0.3)
check(#played == 1 and pressed == 3, 'once per jump')
pawn.z, move.MovementMode = 200, 1 tick()
check(stopped == 0, 'touching the top of the obstacle is not the landing')
move.MovementMode = 3 tick()
pawn.z, move.MovementMode = 92, 1 tick()
check(stopped == 1 and anim.RootMotionMode == 3, 'landing stops the clip and puts root motion back')
local before = pressed tick()
check(pressed == before, 'a short rest after a vault')
tick(1)
check(pressed == before + 1, 'then it vaults again')
tick(0.5)
check(anim.RootMotionMode == 3, 'a jump the game refuses leaves nothing behind')
_G.ImprovedMovementApp.stop()
check(loop == nil, 'stop ends the loop')
check(errored() == 'none', 'no errors: ' .. errored())

io.write('main_test: ' .. passed .. ' checks passed\n')
