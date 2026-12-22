-- Offline test of Scripts/main.lua and Scripts/world.lua against a fake UE4SS: running into a railing switches the
-- character's movement off, carries it along the arc while the clip plays with root motion ignored, and gives the run
-- back at the end. Then the roll: crouch twice presses the dodge, and the character is carried on past it.
-- Run from the repository root: lua5.4 ImprovedMovement/tests/main_test.lua
local boxesWorld = dofile('ImprovedMovement/tests/fake_world.lua')
local vault = dofile('ImprovedMovement/Scripts/vault.lua') -- for the pace on top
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

local played, stopped, placed = {}, 0, {}
local anim = object({ RootMotionMode = 3 })
function anim:SetRootMotionMode(v) self.RootMotionMode = v end
local broken = false
function anim:PlaySlotAnimationAsDynamicMontage(asset, slot, _, _, rate, _, trigger)
    if broken then error('the montage call failed') end
    played[#played + 1] = { slot = slot, mode = self.RootMotionMode, asset = asset, rate = rate, trigger = trigger }
end
function anim:StopSlotAnimation() stopped = stopped + 1 end
local run = { X = 485, Y = 0, Z = 0 }
local move = object({ MovementMode = 1, Velocity = run, push = { X = 2048, Y = 0, Z = 0 } })
function move:SetMovementMode(mode) self.MovementMode = mode if mode == 0 then self.Velocity = { X = 0, Y = 0, Z = 0 } end end
function move:GetCurrentAcceleration() return self.push end
local capsule = object()
function capsule:GetScaledCapsuleRadius() return 36 end
function capsule:GetScaledCapsuleHalfHeight() return 92 end
local pawn = object({ CharacterMovement = move, CapsuleComponent = capsule, yaw = 0, bIsCrouched = false,
    Mesh = object({ GetAnimInstance = function() return anim end }) })
function pawn:IsA() return true end
function pawn:GetAddress() return self.address or 1 end
function pawn:K2_SetActorLocation(v, sweep) check(sweep == false, 'placed without collision') placed[#placed + 1] = v end
function pawn:K2_GetActorLocation() return { X = self.x or 0, Y = self.y or 0, Z = self.z or 92 } end
function pawn:K2_GetActorRotation() return { Yaw = self.yaw } end

local railing, deep, high, ledge = 70, 55, 108, nil
local function theWorld() return boxesWorld({ { railing, railing + deep, 0, high } }, ledge) end
local kismet = object()
function kismet:BoxTraceSingleByProfile(_, from, to, half, _, profile, _, _, _, hit)
    check(profile == 'Pawn', 'traced as what stops a character')
    local d = theWorld().front(from.Z - half.Z, from.Z + half.Z, to.X)
    if d then hit.Distance = d - 1 return true end
    return false
end
function kismet:LineTraceSingleByProfile(_, from, to, _, _, _, _, hit)
    local z = theWorld().top(from.X, from.Z, to.Z)
    if z then hit.Distance = from.Z - z return true end
    return false
end

-- the keys bound to crouch, the ones held, and the dodge presses injected
local keysDown, pressed = {}, 0
local pc = object({ Pawn = pawn, bShowMouseCursor = false })
function pc:IsInputKeyDown(key) return keysDown[key.KeyName] == true end
local subsystem = object()
function subsystem:QueryKeysMappedToAction()
    local out = {}
    for _, name in ipairs({ 'Gamepad_RightThumbstick', 'LeftControl' }) do
        out[#out + 1] = { get = function() return { KeyName = { ToString = function() return name end } } end }
    end
    return out
end
function subsystem:InjectInputVectorForAction(action) check(action.name == 'IA_Dodge', 'only the dodge is pressed') pressed = pressed + 1 end
local ACTIONS = '/Game/Dune/Input/HumanoidMovement/'

local objects = {
    [ACTIONS .. 'IA_Crouch.IA_Crouch'] = object({ name = 'IA_Crouch' }),
    [ACTIONS .. 'IA_Dodge.IA_Dodge'] = object({ name = 'IA_Dodge' }),
    ['/Script/Engine.Default__KismetSystemLibrary'] = kismet,
    ['/Script/DuneSandbox.DunePlayerCharacter'] = object(),
    ['/Map.Map:Level.Controller'] = pc,
}
local missing = {} -- the packages the fake game does not have
local helpers, asked = object(), {}
function helpers:GetAsset(data)
    asked[data.AssetName] = (asked[data.AssetName] or 0) + 1
    if not missing[data.AssetName] then return object({ name = data.AssetName }) end
end
objects['/Script/AssetRegistry.Default__AssetRegistryHelpers'] = helpers
function StaticFindObject(path) return objects[path] end
function FindFirstOf(class)
    if class == 'DunePlayerInputSubsystem' then return subsystem end
    pc.GetFullName = function() return 'DunePlayerController /Map.Map:Level.Controller' end
    return pc
end

_G.ImprovedMovementApp = nil
dofile('ImprovedMovement/Scripts/main.lua')
local function tick(seconds) now = now + (seconds or 0.016) loop() end
local function errored() for _, l in ipairs(logs) do if l:find('error') then return l end end return 'none' end

railing = 500 tick(1)
check(asked.A_IM_Vault_Side_LeftHand01 == 1 and asked.A_IM_Vault_Onto_LeftHand01 == 1 and #played == 0,
    'running loads both clips before there is anything to vault')
tick(1)
check(asked.A_IM_Vault_Side_LeftHand01 == 1, 'and does not ask again at once')
tick(5)
check(asked.A_IM_Vault_Side_LeftHand01 == 2, 'but does now and then')
railing = 70
pawn.yaw = 90 tick(1)
check(#played == 0 and move.MovementMode == 1, 'running sideways or backwards does not vault')
pawn.yaw = 0 move.push = { X = 0, Y = 0, Z = 0 } tick()
check(move.MovementMode == 1, 'sliding to a stop does not vault')
move.push = { X = 2048, Y = 0, Z = 0 } pawn.bIsCrouched = true tick()
check(move.MovementMode == 1, 'crouched does not vault')
pawn.bIsCrouched = false tick()
check(errored() == 'none', 'no errors: ' .. errored())
check(move.MovementMode == 0, "the character's own movement is switched off for the vault")
check(#played == 1 and played[1].slot == 'FullBody' and played[1].mode == 1, 'the clip plays with root motion ignored')
check(played[1].asset.name == 'A_IM_Vault_Side_LeftHand01', 'our clip is loaded and played')
check(math.abs(played[1].rate * 0.6 - 1.4) < 0.01 and played[1].trigger == 0, 'all of it in the time of the vault, fading at the end')
tick(0.1)
local mid = placed[#placed]
check(mid and mid.X > 10 and mid.Z > 92 + 30, 'it is up and forward a tenth of a second in')
tick(0.6)
local last = placed[#placed]
check(math.abs(last.Z - 92) < 0.01 and last.X > railing + 55 + 36, 'it ends on the floor behind the railing')
check(move.MovementMode == 1 and move.Velocity.X > 480, 'and runs on')
check(stopped == 1 and anim.RootMotionMode == 3, 'the clip is stopped and root motion is put back')
local before = #placed tick()
check(#placed == before and move.MovementMode == 1, 'a short rest after a vault')
move.Velocity = run tick(1)
check(move.MovementMode == 0, 'then it vaults again')
move.MovementMode = 3 tick()
check(move.MovementMode == 3 and anim.RootMotionMode == 3, 'something else taking the movement over ends the vault and keeps its mode')
move.MovementMode, move.Velocity = 1, run tick(1)
check(move.MovementMode == 0, 'vaulting')
_G.ImprovedMovementApp.stop()
check(loop == nil and move.MovementMode == 1 and anim.RootMotionMode == 3, 'stopping mid-vault gives everything back')
check(errored() == 'none', 'no errors: ' .. errored())
local overs = 0
for _, l in ipairs(logs) do if l:find('vault over after', 1, true) then overs = overs + 1 end end
check(overs == 3, 'each vault logs how it ended')

broken = true
dofile('ImprovedMovement/Scripts/main.lua')
move.MovementMode, move.Velocity = 1, run tick(1)
check(errored() ~= 'none' and move.MovementMode == 0, 'a clip that fails to start still leaves a vault to finish')
tick(0.7)
check(move.MovementMode == 1 and anim.RootMotionMode == 3, 'and movement and root motion come back')

broken, missing.A_IM_Vault_Side_LeftHand01 = false, true
move.MovementMode, move.Velocity = 1, run tick(5)
local fallback = played[#played]
check(fallback.asset.name == 'A_Human_Climb_Mantle_Up_01', "without our file the game's climbing clip plays")
check(math.abs(fallback.rate * 0.6 - 0.75) < 0.01 and fallback.trigger == -1, 'at its own speed and fade')
local tries = asked.A_IM_Vault_Side_LeftHand01
tick(0.7) tick(5)
check(asked.A_IM_Vault_Side_LeftHand01 == tries, 'a clip that did not load is not looked for again')

-- a ledge behind the railing: nothing at a run; at a sprint over the top, then the fall
tick(0.7)
ledge = railing + 55
local seen = #logs
move.MovementMode, move.Velocity = 1, run tick(1)
check(move.MovementMode == 1, 'at a run there is no vault off a ledge')
move.Velocity = { X = 790, Y = 0, Z = 0 } tick()
check(move.MovementMode == 0, 'a sprint vaults off it')
local stops = stopped
tick(0.45) -- a late frame, past the top of the path
check(math.abs(placed[#placed].Z - (92 + 113)) < 0.01, 'it is placed no further than the top of the path')
check(move.MovementMode == 3 and move.Velocity.X == 790 and move.Velocity.Z == 0, 'and falls from there, still sprinting')
check(stopped == stops and anim.RootMotionMode == 1, 'while the clip plays on')
local places = #placed tick(0.3)
check(#placed == places and move.MovementMode == 3, 'the fall is left to the game')
check(stopped == stops + 1 and anim.RootMotionMode == 3, 'and the clip is stopped when it is over')
local since = table.concat(logs, '', seen + 1)
check(since:find('no floor behind', 1, true) and not since:find('error') and not since:find('had taken over', 1, true),
    'the log says why it fell, with no error and nothing taking over')

-- a crate: up onto it, and on, no faster than the clip
tick(0.7)
ledge, deep, seen = nil, 400, #logs
move.MovementMode, move.Velocity = 1, run tick(1)
check(move.MovementMode == 0, 'a crate is vaulted up onto')
stops = stopped
tick(0.7) -- past the crest
check(math.abs(placed[#placed].Z - (92 + 113)) < 0.01 and move.MovementMode == 1 and move.Velocity.X == vault.pace(0),
    'let go just over its top, at the speed the way up ends with')
local up = played[#played]
check(up.asset.name == 'A_IM_Vault_Onto_LeftHand01' and up.trigger == -1 and math.abs(up.rate - vault.ONTO_RATE) < 0.001,
    'with the clip made for getting up, at the same pace as the character')
move.Velocity = { X = 485, Y = 0, Z = -10 } tick(0.1)
local held = vault.pace(0.8 - vault.ONTO_RISE / vault.ONTO_RATE)
check(math.abs(move.Velocity.X - (held - 2048 * 0.05)) < 1 and move.Velocity.Z == -10,
    "the run is held back, by the game's own push more than the pace (a late frame counts as 0.05 s)")
move.Velocity = { X = 0, Y = 485, Z = 0 } tick()
check(move.Velocity.X == 0 and move.Velocity.Y < 250, 'steering is kept')
move.Velocity = { X = 20, Y = 0, Z = 0 } tick()
check(move.Velocity.X == 20 and stopped == stops, 'so is stopping, while the clip plays on')
tick(1)
check(stopped == stops + 1 and anim.RootMotionMode == 3, 'and is stopped after it')
move.Velocity = run tick()
check(move.Velocity.X == 485, 'then the run is free again')
since = table.concat(logs, '', seen + 1)
check(since:find('up onto it', 1, true) and since:find('on top: 0 cm covered', 1, true) and not since:find('error')
    and not since:find('had taken over', 1, true), 'the log says so, with what was covered and no error')
move.Velocity = run tick(0.4)
check(move.MovementMode == 0, 'again')
tick(0.7)
stops = stopped
move.MovementMode = 3 tick(0.2)
check(stopped == stops + 1 and anim.RootMotionMode == 3 and move.MovementMode == 3, 'off its feet, the clip is over')

high, seen = 384, #logs
move.MovementMode, move.Velocity = 1, run tick(1) tick(1) tick(1.5)
since = table.concat(logs, '', seen + 1)
local _, said = since:gsub('no vault: too tall %(255 cm%)', '')
check(said == 2 and move.MovementMode == 1, 'why a wall is not vaulted is logged, now and then')

-- a half wall: climbed with the clip for the pace, and left standing on top
for _, pace in ipairs({ { 485, 'run', 'Run' }, { 790, 'sprint', 'Spr' } }) do
    high, deep, seen = 189, 25, #logs
    move.MovementMode, move.Velocity = 1, { X = pace[1], Y = 0, Z = 0 } tick(1)
    check(move.MovementMode == 0, 'a half wall is climbed, at ' .. pace[1])
    local climb = played[#played]
    check(climb.asset.name == 'A_IM_Climb_HalfWall_' .. pace[3] .. '_01' and climb.trigger == -1
        and math.abs(climb.rate - vault.CLIMB_RATE) < 0.001, 'with the climb clip for that pace')
    tick(0.6)
    check(move.MovementMode == 0, 'it is carried up')
    tick(1)
    check(math.abs(placed[#placed].Z - (92 + 189)) < 0.01 and move.MovementMode == 1 and move.Velocity.X == 0,
        'and left standing on top')
    since = table.concat(logs, '', seen + 1)
    check(since:find('climbing it (' .. pace[2] .. '), 22 cm deep', 1, true) and not since:find('error'), 'the log says so')
end
missing.A_IM_Climb_HalfWall_Run_01 = true
dofile('ImprovedMovement/Scripts/main.lua')
move.MovementMode, move.Velocity = 1, run tick(5)
check(played[#played].asset.name == 'A_Human_Climb_Mantle_Up_01', "without our climb clip the game's plays, not a vault")

-- without our clip for getting up, the side vault's is the next best
high, missing.A_IM_Vault_Side_LeftHand01, missing.A_IM_Vault_Onto_LeftHand01 = 108, false, true
dofile('ImprovedMovement/Scripts/main.lua')
move.MovementMode, move.Velocity = 1, run tick(5)
check(played[#played].asset.name == 'A_IM_Vault_Side_LeftHand01', 'up onto a crate with the side vault clip')

-- the roll. The numbers first: which way, how fast.
local roll = dofile('ImprovedMovement/Scripts/roll.lua')
for way, v in pairs({ front = { 1, 0 }, front_right = { 1, 1 }, right = { 0, 1 }, back_right = { -1, 1 }, back = { -1, 0 },
    back_left = { -1, -1 }, left = { 0, -1 }, front_left = { 1, -1 } }) do
    check(roll.direction(v[1], v[2], 0) == way, 'dodging ' .. way)
    local w = math.rad(200)
    local x, y = v[1] * math.cos(w) - v[2] * math.sin(w), v[1] * math.sin(w) + v[2] * math.cos(w)
    check(roll.direction(x, y, 200) == way, 'seen from where the character faces: ' .. way)
end
check(roll.speed(0.3, 0.3) == roll.SPEED_FROM and roll.speed(roll.DRIVE_UNTIL, 0.3) == roll.SPEED_TO, 'pushed on, slowing')

missing = {}
objects['/Script/AssetRegistry.Default__AssetRegistryHelpers'] = helpers
high, ledge, railing = 108, nil, 5000 -- nothing near
move.MovementMode, move.CustomMovementMode, move.Velocity = 1, 0, { X = 0, Y = 0, Z = 0 }
move.GroundFriction, move.BrakingFriction, move.BrakingDecelerationWalking = 8, 2, 2048
dofile('ImprovedMovement/Scripts/main.lua')
local rolls_from = #logs
tick(1) tick(5)
local _, listings = table.concat(logs, '', rolls_from + 1):gsub('crouch keys: Gamepad_RightThumbstick, LeftControl', '')
check(listings == 1, 'the keys bound to crouch are logged once')
check(asked.A_IM_Roll_Front_Shoulder01 >= 1 and asked.A_IM_Roll_Back_Shoulder_01 >= 1, 'the rolls are loaded standing')
local function tap(key) keysDown[key or 'LeftControl'] = true tick() keysDown[key or 'LeftControl'] = nil tick() end
tap() tick(1)
tap()
check(pressed == 0, 'two taps far apart are not a roll')
tick(0.1) seen = #logs
local plays = #played
tap()
check(pressed > 0, 'two quick taps press the dodge')
check(#played == plays, 'and no clip plays before the game dodges')

local function dash(x, y)
    move.MovementMode, move.Velocity = 6, { X = x, Y = y, Z = 0 }
    tick()
    return played[#played]
end
local function braking() return move.GroundFriction == 0 and move.BrakingFriction == 0 and move.BrakingDecelerationWalking == 0 end
local function whole() return move.GroundFriction == 8 and move.BrakingFriction == 2 and move.BrakingDecelerationWalking == 2048 end
pawn.yaw = 0
local clip = dash(860, 0)
check(clip.asset.name == 'A_IM_Roll_Front_Shoulder01' and clip.slot == 'FullBody' and clip.mode == 1,
    'the dodge starts: the clip for its direction plays, root motion ignored')
check(math.abs(clip.rate * roll.TIME - 1.5) < 0.001 and clip.trigger == -1, 'all of it in the time of the roll')
tick(0.2)
check(move.Velocity.X == 860 and whole(), 'the dodge itself is left alone')
move.MovementMode, move.Velocity = 1, { X = 560, Y = 0, Z = -5 }
tick(0.07)
check(move.Velocity.X == roll.SPEED_FROM and move.Velocity.Z == -5 and braking(), 'after it the character is pushed on, not braked')
tick(0.3)
check(move.Velocity.X < roll.SPEED_FROM and move.Velocity.X > roll.SPEED_TO, 'slowing down')
move.Velocity = { X = 100, Y = 80, Z = 0 }
tick(0.1)
check(move.Velocity.Y == 0 and move.Velocity.X > roll.SPEED_TO, 'in the way it dodged, whatever pushes')
tick(0.4)
check(whole(), 'braking is back before the end')
pawn.x, pawn.y, pawn.yaw = 294, 392, 30
local stops2 = stopped
tick(0.5)
check(stopped == stops2 + 1 and anim.RootMotionMode == 3, 'and the clip is stopped and root motion put back')
since = table.concat(logs, '', seen + 1)
check(since:find('roll: front, dodging at 860', 1, true) and since:find('roll over after', 1, true) and not since:find('error'),
    'the log says which way')
check(since:find('490 cm on, turned 30 degrees', 1, true), 'and how far it went and turned')
pawn.x, pawn.y, pawn.yaw = 0, 0, 0

local function roll_again() tick(1) move.MovementMode, move.Velocity = 1, { X = 0, Y = 0, Z = 0 } tap() tap('Gamepad_RightThumbstick') end
roll_again()
check(dash(0, 860).asset.name == 'A_IM_Roll_Right_Shoulder01', 'a dodge to the right, with the other key too')
move.MovementMode = 3 tick()
check(whole() and anim.RootMotionMode == 3 and move.MovementMode == 3, 'off a ledge the roll ends and the fall is left alone')
roll_again()
check(dash(-860, 0).asset.name == 'A_IM_Roll_Back_Shoulder_01', 'a dodge backwards')
move.MovementMode = 1 tick(0.3)
check(braking(), 'pushed on')
_G.ImprovedMovementApp.stop()
check(whole() and anim.RootMotionMode == 3, 'stopping mid-roll puts the braking and root motion back')
dofile('ImprovedMovement/Scripts/main.lua')

-- no roll: the game did not dodge, a menu is open, not walking
seen, plays = #logs, #played
roll_again()
move.Velocity = { X = 485, Y = 0, Z = 0 }
tick(0.4)
check(#played == plays and table.concat(logs, '', seen + 1):find('no roll', 1, true), 'a refused dodge is no roll')
pc.bShowMouseCursor = true
local before_press = pressed
roll_again()
check(pressed == before_press and table.concat(logs, '', seen + 1):find('no roll: a menu is open', 1, true), 'not from a menu')
pc.bShowMouseCursor = false
tick(1) move.MovementMode = 6 move.CustomMovementMode = 2 tap() tap()
check(pressed == before_press and logs[#logs]:find('no roll: not walking (movement mode 6, custom 2)', 1, true),
    'not while climbing')
move.CustomMovementMode = 0

-- while rolling nothing is vaulted
move.MovementMode = 1
roll_again()
dash(860, 0)
railing = 70
move.MovementMode, move.Velocity, plays = 1, run, #played
tick(0.2)
check(move.MovementMode == 1 and #played == plays, 'running into a railing mid-roll does not vault')
tick(2) tick(0.5)
check(move.MovementMode == 0, 'after it, it does')
check(not table.concat(logs, '', rolls_from + 1):find('error', 1, true), 'no errors while rolling')

-- without our clips the second tap is the game's dodge and nothing more
for _, way in ipairs(roll.WAYS) do missing[roll.CLIPS[way].name] = true end
dofile('ImprovedMovement/Scripts/main.lua')
railing = 5000
tick(1) tick(1)
seen, plays, before_press = #logs, #played, pressed
roll_again()
dash(860, 0)
check(pressed > before_press and #played == plays, 'the dodge is pressed, with no clip')
move.MovementMode, move.Velocity = 1, { X = 560, Y = 0, Z = 0 }
tick(0.3) tick(0.3)
check(whole() and move.Velocity.X == 560 and table.concat(logs, '', seen + 1):find('no roll clip', 1, true),
    'and the character is not pushed on')

io.write('main_test: ' .. passed .. ' checks passed\n')
