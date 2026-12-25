-- Offline test of Scripts/main.lua and Scripts/world.lua against a fake UE4SS: running into a railing switches the
-- character's movement off, carries it along the arc while the clip plays with root motion ignored, and gives the run
-- back at the end. Then the roll: crouch twice presses the dodge, and the character is carried on past it. Then the wall
-- kick: crouch in the air beside a wall sends the character off it.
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
function anim:PlaySlotAnimationAsDynamicMontage(asset, slot, blend, _, rate, _, trigger, from)
    if broken then error('the montage call failed') end
    played[#played + 1] = { slot = slot, mode = self.RootMotionMode, asset = asset, blend = blend, rate = rate, trigger = trigger, from = from }
end
function anim:StopSlotAnimation() stopped = stopped + 1 end
local run = { X = 485, Y = 0, Z = 0 }
local move = object({ MovementMode = 1, Velocity = run, push = { X = 2048, Y = 0, Z = 0 }, GravityScale = 1.75,
    bOrientRotationToMovement = true, bCanWalkOffLedges = true })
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
function pawn:K2_SetActorRotation(rotation) self.yaw = rotation.Yaw end

local railing, deep, high, ledge = 70, 55, 108, nil
-- what a trace can hit: the building, and a pentashield standing on the railing (`access` = how many may walk through it)
local building = object({ IsA = function() return false end })
local shield
local function pentashield(access)
    return object({ box = { railing + 20, railing + 35, high, 400 }, IsA = function(_, class) return class.name == 'PentashieldBase' end,
        m_PlayersWithAccess = { GetArrayNum = function() return access end } })
end
-- the answer of `ask(world)` and what gave it, with the actors in `ignored` left out
local function meets(ignored, hit, ask)
    local boxes = { { railing, railing + deep, 0, high } }
    local answer = ask(boxesWorld(boxes, ledge))
    local actor, left = building, false
    for _, a in ipairs(ignored) do left = left or a == shield end
    if shield and not left then
        boxes[2] = shield.box
        local with = ask(boxesWorld(boxes, ledge))
        if with ~= answer then answer, actor = with, shield end
    end
    hit.HitObjectHandle = { Actor = { Get = function() return actor end } }
    return answer
end
local kismet = object()
local walls -- for the wall kick, instead of the boxes: planes across X, { x = cm, faces = -1 or 1 (their normal's X) }
function kismet:BoxTraceSingleByProfile(_, from, to, half, _, profile, _, ignored, _, hit)
    check(profile == 'Pawn', 'traced as what stops a character')
    if walls then
        local dx, dy = to.X - from.X, to.Y - from.Y
        for _, wall in ipairs(walls) do
            local part = dx * wall.faces < 0 and (wall.x - from.X) / dx
            if part and part >= 0 and part <= 1 then
                -- the box's corner touches a slanted wall first: the wider it is, the shorter it reads
                hit.Distance = part * math.sqrt(dx * dx + dy * dy) - 1 - half.Y * math.abs(dy / dx)
                hit.ImpactNormal = { X = wall.faces, Y = 0, Z = 0 }
                hit.HitObjectHandle = { Actor = { Get = function() return building end } }
                return true
            end
        end
        return false
    end
    local d = meets(ignored, hit, function(world) return world.front(from.Z - half.Z, from.Z + half.Z, to.X) end)
    if d then hit.Distance = d - 1 return true end
    return false
end
function kismet:LineTraceSingleByProfile(_, from, to, _, _, ignored, _, hit)
    local z = meets(ignored, hit, function(world) return world.top(from.X, from.Z, to.Z) end)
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
    ['/Script/DuneSandbox.PentashieldBase'] = object({ name = 'PentashieldBase' }),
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

-- the game's rules against using the hands: tags the character carries, counted; its dodge has one of its own
objects['/Script/DuneSandbox.DuneCheatManager'] = object({ name = 'DuneCheatManager' })
local rules, halted = {}, 0
function StaticConstructObject(class, outer)
    check(class.name == 'DuneCheatManager' and outer == pc, 'a cheat manager is made inside the player controller')
    local cheats = object()
    function cheats:AddCharacterLooseGameplayTag(tag) rules[tag] = (rules[tag] or 0) + 1 end
    function cheats:RemoveCharacterLooseGameplayTag(tag) if rules[tag] then rules[tag] = rules[tag] > 1 and rules[tag] - 1 or nil end end
    return cheats
end
pawn.Controller, pawn.m_bHasWeaponInHand = pc, true
function pawn:ClientStopFire() halted = halted + 1 end
pawn.m_WeaponComponent = object({ ServerEndWeaponAttack = function() halted = halted + 1 end })
local function hands_free() return next(rules) == nil end
local function hands_bound()
    for _, what in ipairs({ 'Attack', 'ADS', 'Reload', 'ItemSwitch', 'HolsterUnholsterInput', 'Healing', 'Interaction', 'GameplayAction' }) do
        if rules['Rules.Block.' .. what] ~= 1 then return false end
    end
    return true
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
local _, said = since:gsub('no vault: too tall %(290 cm%)', '')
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

-- a pentashield standing on a railing or a half wall (the user's base, 2026-12-25: 'no room above'): no obstacle when the
-- player may walk through it, a wall when nobody may
tick(2)
missing = {}
for _, on in ipairs({ { 'a railing', 108, 55 }, { 'a half wall', 189, 25 } }) do
    high, deep = on[2], on[3]
    for _, access in ipairs({ 0, 1 }) do
        dofile('ImprovedMovement/Scripts/main.lua')
        shield, seen = pentashield(access), #logs
        move.MovementMode, move.Velocity = 1, run tick(5)
        since = table.concat(logs, '', seen + 1)
        check(not since:find('error'), 'no errors: ' .. errored())
        if access == 0 then
            check(move.MovementMode == 1 and since:find('no vault: no room above', 1, true), 'a shut shield on ' .. on[1] .. ' is a wall')
        else
            check(move.MovementMode == 0, 'an open shield on ' .. on[1] .. ' is looked through')
            tick(2)
            check(move.MovementMode == 1 and placed[#placed].X > railing, 'and the character gets to the other side or on top')
        end
    end
end
shield, high, deep = nil, 108, 55
move.MovementMode, move.Velocity = 1, run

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
check(hands_free() and halted == 0, 'nor are the hands bound')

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
check(hands_bound() and halted == 2, 'from its start no shooting, reloading or using anything, and a held trigger is let go')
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
check(hands_bound() and halted == 2, 'the hands are not, until the clip is over')
pawn.x, pawn.y, pawn.yaw = 294, 392, 30
local stops2 = stopped
tick(0.5)
check(stopped == stops2 + 1 and anim.RootMotionMode == 3, 'and the clip is stopped and root motion put back')
check(hands_free(), 'and the hands are free')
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
check(hands_free(), 'with the hands free')
roll_again()
check(dash(-860, 0).asset.name == 'A_IM_Roll_Back_Shoulder_01', 'a dodge backwards')
move.MovementMode = 1 tick(0.3)
check(braking(), 'pushed on')
_G.ImprovedMovementApp.stop()
check(whole() and anim.RootMotionMode == 3 and hands_free(), 'stopping mid-roll puts the braking and root motion back, and frees the hands')
dofile('ImprovedMovement/Scripts/main.lua')

-- no roll: the game did not dodge, a menu is open, not walking
seen, plays = #logs, #played
roll_again()
move.Velocity = { X = 485, Y = 0, Z = 0 }
tick(0.4)
check(#played == plays and table.concat(logs, '', seen + 1):find('no roll', 1, true), 'a refused dodge is no roll')
check(hands_free(), 'and binds nothing')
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

-- the hands: freed on whatever character the player has next, and as soon as it can be done
move.MovementMode, railing = 1, 5000
tick(1) roll_again() dash(860, 0)
pawn.address = 2 tick()
check(hands_free(), 'a new character mid-roll has its hands free')
pawn.address, anim.RootMotionMode = nil, 3 -- (its own animation, never touched)
halted, pawn.m_bHasWeaponInHand = 0, false
roll_again() dash(860, 0)
check(hands_bound() and halted == 0, 'with nothing in hand there is no trigger to let go')
move.MovementMode, pawn.Controller = 1, nil
tick(roll.TIME + 0.1)
check(hands_bound() and whole(), 'the roll is over, but the character has no controller to lift the rules through')
pawn.Controller = pc
tick()
check(hands_free(), 'they are lifted once it has')
pawn.m_bHasWeaponInHand = true

-- without our clips the second tap is the game's dodge and nothing more
for _, way in ipairs(roll.WAYS) do missing[roll.CLIPS[way].name] = true end
dofile('ImprovedMovement/Scripts/main.lua')
railing = 5000
tick(1) tick(1)
seen, plays, before_press = #logs, #played, pressed
roll_again()
dash(860, 0)
check(pressed > before_press and #played == plays, 'the dodge is pressed, with no clip')
check(hands_free(), 'and the game\'s own rules for its dodge')
move.MovementMode, move.Velocity = 1, { X = 560, Y = 0, Z = 0 }
tick(0.3) tick(0.3)
check(whole() and move.Velocity.X == 560 and table.concat(logs, '', seen + 1):find('no roll clip', 1, true),
    'and the character is not pushed on')

-- the wall kick. The numbers first.
local kick = dofile('ImprovedMovement/Scripts/wallkick.lua')
local up, speed, top = kick.flight(60, 1715)
check(math.abs(up * top - 1715 * top * top / 2 - kick.RISE) < 0.01, 'the top of a kick is RISE above its start')
check(math.abs(60 + speed * top - kick.TILE) < 0.01, 'and a floor tile from the wall')
local function met(yaw, distance, nx, ny, nz) return { yaw = yaw, distance = distance, nx = nx, ny = ny, nz = nz or 0 } end
local one = kick.wall({ met(0, 90, -1, 0), met(90, 60, 0, -1), met(180, 50, 1, 0, 0.9) }, 0, 0)
check(one.distance == 60 and one.ny == -1, 'the nearest upright wall is kicked, not a slope')
check(math.abs(kick.wall({ met(45, 84.85, -1, 0) }, 0, 0).distance - 60) < 0.1, 'measured straight to it')
check(not kick.wall({ met(0, kick.REACH + 5, -1, 0) }, 0, 0), 'not one out of reach')
local none, why = kick.wall({ met(0, 60, -1, 0) }, -500, 0)
check(not none and why:find('going away', 1, true), 'nor one the character is leaving')
check(kick.wall({ met(0, 60, -1, 0) }, 500, 200), 'one it flies into, yes')

move.AirControl = 0.3
function move:IsUsingSuspensorBelt() return self.belt == true end
function move:IsSuspending() return false end
keysDown, missing, railing = {}, {}, 5000
local function ground() move.MovementMode, move.Velocity, pawn.x, pawn.z, pawn.yaw = 1, { X = 0, Y = 0, Z = 0 }, 0, 92, 0 end
ground()
dofile('ImprovedMovement/Scripts/main.lua')
tick(1)
check(asked.A_IM_WallKick_Turn_Back_01 >= 1, 'the kick is loaded standing')
local kicks_from = #logs
local function press() keysDown.LeftControl = true tick() keysDown.LeftControl = nil end
local function back() return move.AirControl == 0.3 and move.bOrientRotationToMovement == true and anim.RootMotionMode == 3 end
local function since_has(from, what) return table.concat(logs, '', from + 1):find(what, 1, true) ~= nil end
local A, B = { x = 60, faces = -1 }, { x = -400, faces = 1 }
walls = { A }
press() tick()
check(not since_has(kicks_from, 'wall kick') and move.MovementMode == 1, 'on the ground crouch is no kick, and nothing is logged')

local function jump() tick(1) ground() tick() move.MovementMode, move.Velocity = 3, { X = 200, Y = 0, Z = 100 } tick(0.4) end
jump()
plays = #played
press()
up, speed, top = kick.flight(kick.PLANT_AT, 980 * 1.75)
local slide = (60 - kick.PLANT_AT) / kick.PLANT
local function pushed_off(way)
    return math.abs(move.Velocity.X - way * speed) < 0.01 and move.Velocity.Y == 0 and math.abs(move.Velocity.Z - up) < 0.01
end
check(math.abs(move.Velocity.X - slide) <= 2 / kick.PLANT and move.Velocity.Y == 0 and move.Velocity.Z == 0,
    'crouch in the air beside a wall: held on it first, drawn to where the foot reaches')
check(math.abs(math.abs(pawn.yaw) - 180) < 0.01 and move.AirControl == 0 and move.bOrientRotationToMovement == false,
    'turned away, with no steering')
local clip = played[#played]
check(#played == plays + 1 and clip.asset.name == 'A_IM_WallKick_Turn_Back_01' and clip.blend == 0 and clip.mode == 1
    and math.abs(clip.rate - 1) < 0.001, 'its clip plays at once, at its own speed')
move.Velocity = { X = 0, Y = 0, Z = -30 }
tick()
press()
check(move.Velocity.Z == 0 and #played == plays + 1, 'gravity does not build up there, and crouch again does nothing yet')
tick(kick.PLANT + 0.01)
check(pushed_off(-1), 'then straight off the wall and up')
move.Velocity, pawn.x, pawn.z = { X = 100, Y = 50, Z = 400 }, -100, 200
tick(0.1)
check(math.abs(move.Velocity.X + speed) < 0.01 and move.Velocity.Y == 0 and move.Velocity.Z == 400,
    'the way across is held, the rise and fall left to the game')
seen, pawn.x = #logs, -20
press()
check(since_has(seen, 'no wall kick: already going away') and move.AirControl == 0, 'the same wall is not kicked twice')
pawn.x, pawn.z = -450, 340
tick(0.41)
check(move.AirControl == 0.3 and move.bOrientRotationToMovement == false and since_has(seen, 'wall kick: 450 cm away, 248 up'),
    'at the top it steers again')
move.Velocity = { X = -200, Y = 0, Z = -50 }
tick(0.02)
check(move.Velocity.X == -200, 'and flies as it likes')
stops = stopped
tick(0.2)
check(back() and stopped == stops + 1 and since_has(seen, 'wall kick over: flown, turned 0 degrees'), 'then the kick is over')

-- two walls: kicked off the second before the first kick is over
jump()
press()
walls = { A, B }
pawn.x = -340
tick(0.3)
seen = #logs
press()
check(since_has(seen, 'kicked again') and move.Velocity.Z == 0 and math.abs(pawn.yaw) < 0.01 and move.AirControl == 0,
    'planted on the other wall')
tick(kick.PLANT + 0.01)
check(pushed_off(1), 'and off it, back the way it came')
walls = { A }
tick(1)
check(back(), 'and the steering it had before the first kick is what comes back')

local function mid_kick() jump() press() check(move.AirControl == 0, 'kicking') end
mid_kick() move.MovementMode = 1 tick()
check(back(), 'landing ends the kick')
mid_kick() move.MovementMode = 6 tick()
check(back() and move.MovementMode == 6, 'so does taking hold of a wall')
-- crouch on a wall lets go of it: by the time the press is seen the character is falling, and must not be kicked off
seen, plays = #logs, #played
press()
check(not since_has(seen, 'wall kick') and move.MovementMode == 6, 'hanging on a wall, crouch is no kick')
tick()
move.MovementMode = 3
press()
check(move.AirControl == 0.3 and #played == plays and since_has(seen, 'no wall kick: let go of a wall, none until the ground'),
    'nor is the press that lets go of it')
tick()
press()
check(move.AirControl == 0.3 and #played == plays, 'nor one later in that fall')
mid_kick() move.belt = true tick()
check(back(), 'and the suspensor belt')
seen = #logs
jump() press()
check(move.AirControl == 0.3 and since_has(seen, 'no wall kick: the suspensor belt is on'), 'no kick with the belt on')
move.belt, pc.bShowMouseCursor, seen = false, true, #logs
jump() press()
check(move.AirControl == 0.3 and since_has(seen, 'no wall kick: a menu is open'), 'nor from a menu')
pc.bShowMouseCursor, walls, seen = false, {}, #logs
jump() press()
check(move.AirControl == 0.3 and since_has(seen, 'no wall kick: no wall in reach'), 'nor with no wall')
walls = { A }
mid_kick() pawn.address = 2 tick() pawn.address = nil
move.AirControl, move.bOrientRotationToMovement, anim.RootMotionMode = 0.3, true, 3 -- the new character has its own
mid_kick() _G.ImprovedMovementApp.stop()
check(back(), 'stopping mid-kick gives everything back')
dofile('ImprovedMovement/Scripts/main.lua')

-- a tap in the air is not the first of a roll's two
before_press, walls = pressed, {}
jump() press()
move.MovementMode = 1 tick()
press()
check(pressed == before_press, 'one tap in the air and one on the ground are no roll')

-- off a ledge out of a roll, and into a wall: the roll ends first, then the kick
walls = { A }
roll_again()
dash(860, 0)
move.MovementMode, move.Velocity = 1, { X = 560, Y = 0, Z = 0 }
tick(0.3)
check(braking(), 'rolling')
move.MovementMode, pawn.x, pawn.yaw, stops, plays = 3, 0, 0, stopped, #played
press()
check(whole() and stopped == stops + 1 and #played == plays + 1 and move.AirControl == 0 and anim.RootMotionMode == 1,
    'the roll is over, braking and all, and the kick has its clip')
tick(kick.PLANT + 0.01) tick(1)
check(back(), 'and ends')

-- without our clip the kick still carries the character
missing.A_IM_WallKick_Turn_Back_01 = true
dofile('ImprovedMovement/Scripts/main.lua')
plays = #played
mid_kick()
tick(kick.PLANT + 0.01)
check(#played == plays and pushed_off(-1), 'off the wall, with no clip')
tick(1)
check(back(), 'and it ends the same way')
check(not table.concat(logs, '', kicks_from + 1):find('error', 1, true), 'no errors while kicking')

-- the landing roll: down from a wall's height or more, the character rolls, with no dodge
check(roll.hard(384, 1090), 'a drop off a wall, seen last a frame or two before the ground, is rolled out of')
check(not roll.hard(370, 1120), 'a wall kick off flat ground is not')
check(not roll.hard(600, 300), 'nor a slow way down with the belt, however high')
walls, missing, pawn.address = {}, {}, nil
dofile('ImprovedMovement/Scripts/main.lua')
ground() tick(1)
local function left_alone() return whole() and move.bOrientRotationToMovement == true and move.bCanWalkOffLedges == true end
local function going(mode, height, down, x, y) -- the next frame finds the character so, `height` cm above the floor
    move.MovementMode, pawn.z, move.Velocity = mode, 92 + height, { X = x or 0, Y = y or 0, Z = -(down or 0) }
end
local function fall(drop, down, x, y) -- off the ground to `drop` cm up and back down, seen last at `down` cm/s
    tick(1) ground() tick()
    going(3, drop, 0, x, y) tick()
    going(3, 20, down, x, y) tick()
    going(1, 0, 0, x, y)
    seen, plays = #logs, #played
end
local function land(...) fall(...) tick() end
land(120, 640)
check(#played == plays and left_alone(), 'a jump is left to the game')
land(370, 1120)
check(#played == plays and since_has(seen, 'no landing roll: 370 cm down'), 'so is a kick off flat ground, and the log says how far')
land(600, 300)
check(#played == plays, 'and a slow descent')
land(385, 1120)
local clip = played[#played]
check(#played == plays + 1 and clip.asset.name == 'A_IM_Roll_Front_Shoulder01' and anim.RootMotionMode == 1,
    'off a wall: the forward roll')
check(clip.from == roll.LAND_SKIP and math.abs(clip.rate * roll.TIME - 1.5) < 0.001, 'from past its jog and dive, at its pace')
check(math.abs(move.Velocity.X - roll.SPEED_FROM) < 0.01 and move.Velocity.Y == 0 and braking()
    and move.bOrientRotationToMovement == false and move.bCanWalkOffLedges == false,
    'pushed on the way it faces, unable to roll off an edge')
check(hands_bound(), 'nor to use its hands')
tick(roll.TIME - roll.LAND_SKIP * roll.TIME / 1.5 + 0.01)
check(left_alone() and hands_free() and anim.RootMotionMode == 3 and since_has(seen, 'landing roll: 385 cm down') and since_has(seen, 'roll over'),
    'it ends with the clip, and all is given back')
land(500, 1300, 0, 300)
check(pawn.yaw == 90 and math.abs(move.Velocity.Y - roll.SPEED_FROM) < 0.01 and math.abs(move.Velocity.X) < 0.01,
    'a fall that was going somewhere rolls that way')
tick(roll.TIME)
-- walked off a wall: the capsule sinks round the edge before it falls
tick(1) ground() going(1, 385) tick() going(1, 355) tick(0.1)
going(3, 354) tick() going(3, 20, 1100) tick()
going(1, 0) plays = #played tick()
check(#played == plays + 1, 'the height stood at counts, not the one the fall began at')
tick(roll.TIME)
land(400, 1140) move.MovementMode = 3 tick()
check(left_alone() and anim.RootMotionMode == 3, 'falling again ends it')
land(400, 1140) _G.ImprovedMovementApp.stop()
check(left_alone() and anim.RootMotionMode == 3, 'so does stopping the mod')
dofile('ImprovedMovement/Scripts/main.lua')
fall(400, 1140) pawn.address = 2 tick()
check(#played == plays and left_alone(), 'a new character does not roll for the old one\'s fall')
pawn.address = nil
fall(400, 1140) tick(1)
check(#played == plays and left_alone(), 'nor one for a fall long past')
missing.A_IM_Roll_Front_Shoulder01 = true
dofile('ImprovedMovement/Scripts/main.lua')
land(400, 1140)
check(#played == plays and left_alone() and move.Velocity.X == 0, 'without the clip there is no landing roll')

io.write('main_test: ' .. passed .. ' checks passed\n')
