-- Drives the player through dodges and crouch taps (about a minute) and logs every frame to dodge.txt in the bridge
-- folder. Every step starts from where the character stood; it is put back there at the end. S.abort = true stops it.
-- Needs open level ground: 10 m around for the dodges, DASH_YAW; 25 m for the runs, RUN_YAW (scan first).
local OUT = 'Z:/home/wisedragoon/Downloads/Mods/Dune/Dune Launcher/Mods/DevBridge/bridge/dodge.txt'
local DASH_YAW, RUN_YAW = 22.5, 315
local IA = '/Game/Dune/Input/HumanoidMovement/'
local CLIP = 'A_IM_Climb_HalfWall_Run_01'
local CLIP_FOLDER = '/Game/ImprovedMovement/Animations/VaultClips/'
local function path(o) return o:GetFullName():match('^%S+ (.+)$') end
local function bit(v) return v == true and 1 or 0 end

local function player()
    local pc = FindFirstOf('DunePlayerController')
    if not valid(pc) then return end
    local pawn = pc.Pawn
    if valid(pawn) and valid(pawn.CharacterMovement) and valid(pawn.CapsuleComponent) and valid(pawn.Mesh) then
        return pc, pawn, pawn.CharacterMovement
    end
end

local pc, pawn, move = player()
if not pc then return 'no player' end
if move.MovementMode ~= 1 or pawn.bIsCrouched == true then return 'not standing' end
local sub = FindFirstOf('DunePlayerInputSubsystem')
if not valid(sub) then return 'no input subsystem' end
local at = pawn:K2_GetActorLocation()
local origin = { X = at.X, Y = at.Y, Z = at.Z }
local facing, view = pawn:K2_GetActorRotation().Yaw, pc:GetControlRotation().Yaw

local f = assert(io.open(OUT, 'w'))
for _, action in ipairs({ 'IA_Crouch', 'IA_Dodge', 'IA_Sprint' }) do
    local a = StaticFindObject(IA .. action .. '.' .. action)
    if valid(a) then
        local bound = sub:QueryKeysMappedToAction(a)
        for i = 1, #bound do
            local ok, name = pcall(function() return bound[i].KeyName:ToString() end)
            f:write('key ', action, ' ', tostring(name), '\n')
        end
    end
end

-- the player's own stamina attribute set: its path, looked up again every frame
local stamina
local mine = { [pawn:GetAddress()] = true }
if valid(pawn.PlayerState) then mine[pawn.PlayerState:GetAddress()] = true end
for _, set in ipairs(FindAllOf('DuneCharacterAttributeSet') or {}) do
    if valid(set) then
        local outer = set:GetOuter()
        if valid(outer) and mine[outer:GetAddress()] then stamina = path(set) end
    end
end

local function press(action)
    local a = StaticFindObject(IA .. action .. '.' .. action)
    if valid(a) then sub:InjectInputVectorForAction(a, { X = 1, Y = 0, Z = 0 }, {}, {}) end
end

-- A step: dur seconds; push = degrees from the base yaw the character is pushed to, until `stop` (or the dodge
-- starts); presses = { { action, from, to } }; clip = play our clip at that time; extend = seconds of pushed speed
-- once the dodge ends.
local function tap(t) return { 'IA_Crouch', t, t + 0.06 } end
local function dodge(t) return { 'IA_Dodge', t, t + 0.06 } end
local STEPS = {
    { name = 'dodge_fwd', dur = 1.6, push = 0, presses = { dodge(0.2) } },
    { name = 'dodge_back', dur = 1.6, push = 180, presses = { dodge(0.2) } },
    { name = 'dodge_left', dur = 1.6, push = -90, presses = { dodge(0.2) } },
    { name = 'dodge_right', dur = 1.6, push = 90, presses = { dodge(0.2) } },
    { name = 'dodge_still', dur = 1.6, presses = { dodge(0.2) } },
    { name = 'dodge_clip', dur = 1.8, push = 0, presses = { dodge(0.2) }, clip = 0.22 },
    { name = 'dodge_extend', dur = 2.0, push = 0, presses = { dodge(0.2) }, extend = 0.5 },
    { name = 'tap_once', dur = 1.5, presses = { tap(0.2) } },
    { name = 'double_tap', dur = 1.8, push = 0, late = true, presses = { tap(0.2), tap(0.4), dodge(0.42) } },
    { name = 'crouched_dodge', dur = 2.0, push = 0, late = true, presses = { tap(0.2), dodge(0.8) } },
    { name = 'run_double_tap', dur = 2.6, run = true, push = 0, stop = 1.45,
        presses = { tap(1.2), tap(1.4), dodge(1.42) } },
    { name = 'sprint_double_tap', dur = 3.4, run = true, push = 0, stop = 2.25,
        presses = { { 'IA_Sprint', 0.3, 2.0 }, tap(2.0), tap(2.2), dodge(2.22) } },
}
local PAUSE = 2.5

local i, t0, dodged, ended, playing, rootMode = 0, nil, false, nil, false, nil

local function base(step) return step.run and RUN_YAW or DASH_YAW end

local function home(yaw)
    local pc, pawn, move = player()
    if not pc then return end
    move:StopMovementImmediately()
    pawn:K2_SetActorLocation(origin, false, {}, true)
    pawn:K2_SetActorRotation({ Pitch = 0, Yaw = yaw, Roll = 0 }, true)
    pc:SetControlRotation({ Pitch = -15, Yaw = yaw, Roll = 0 })
end

local function animOf(pawn)
    local anim = pawn.Mesh:GetAnimInstance()
    if valid(anim) then return anim end
end

local function stopClip(pawn)
    if not playing then return end
    local anim = animOf(pawn)
    if anim then
        anim:StopSlotAnimation(0.2, FName('FullBody'))
        anim:SetRootMotionMode(rootMode)
    end
    playing = false
end

local function finish(why)
    pcall(function()
        local _, pawn = player()
        stopClip(pawn)
        home(facing)
        local pc = player()
        pc:SetControlRotation({ Pitch = -15, Yaw = view, Roll = 0 })
    end)
    f:write('end ', why, '\n')
    f:close()
    S.running = false
end

local function tick()
    local ok, err = pcall(function()
        local pc, pawn, move = player()
        if not pc then return finish('no player') end
        if S.abort then return finish('aborted') end
        local now = os.clock()
        local step = STEPS[i]
        if not step or now - t0 >= step.dur + PAUSE then
            i, t0, dodged, ended = i + 1, now, false, nil
            step = STEPS[i]
            if not step then return finish('done') end
            stopClip(pawn)
            home(base(step))
            return ExecuteInGameThreadWithDelay(1, tick)
        end
        local t = now - t0
        local l = pawn:K2_GetActorLocation()
        if l.Z < origin.Z - 250 then return finish('fell') end
        if t >= step.dur then -- between steps: settle, stand up again
            if pawn.bIsCrouched == true and t - step.dur > 0.3 and t - step.dur < 0.36 then press('IA_Crouch') end
            if t - step.dur < 0.1 then stopClip(pawn) end
            return ExecuteInGameThreadWithDelay(1, tick)
        end
        if move.MovementMode == 6 then dodged = true end
        if dodged and move.MovementMode == 1 and not ended then ended = t end
        for _, p in ipairs(step.presses) do
            if t >= p[2] and t < p[3] then press(p[1]) end
        end
        if step.push then
            local w = math.rad(base(step) + step.push)
            local dir = { X = math.cos(w), Y = math.sin(w), Z = 0 }
            local pushing = step.stop and t < step.stop or not step.stop and (step.late and t < 0.5 or not dodged and t < 0.5)
            if pushing then pawn:AddMovementInput(dir, 1.0, false) end
            if step.extend and ended and t - ended < step.extend then
                pawn:AddMovementInput(dir, 1.0, false)
                move.Velocity = { X = dir.X * 600, Y = dir.Y * 600, Z = move.Velocity.Z }
            end
        end
        if step.clip and not playing and t >= step.clip and t < step.clip + 0.1 then
            local helpers = StaticFindObject('/Script/AssetRegistry.Default__AssetRegistryHelpers')
            local asset = helpers:GetAsset({ PackageName = FName(CLIP_FOLDER .. CLIP), AssetName = FName(CLIP) })
            local anim = animOf(pawn)
            if anim and valid(asset) then
                rootMode, playing = anim.RootMotionMode, true
                anim:SetRootMotionMode(1)
                anim:PlaySlotAnimationAsDynamicMontage(asset, FName('FullBody'), 0.1, 0.2, 1.0, 1, -1.0, 0.0)
                f:write('clip played\n')
            end
        end
        local v = move.Velocity
        local set = stamina and StaticFindObject(stamina)
        local left = valid(set) and set.CurrentStamina.CurrentValue or -1
        local montage, anim = '-', animOf(pawn)
        if anim then
            local m = anim:GetCurrentActiveMontage()
            if valid(m) then montage = m:GetFName():ToString() end
        end
        local pelvis, head = pawn.Mesh:GetSocketLocation(FName('pelvis')), pawn.Mesh:GetSocketLocation(FName('head'))
        local w = math.rad(base(step))
        local dx, dy = l.X - origin.X, l.Y - origin.Y
        f:write(string.format('%s t %.3f fwd %.0f right %.0f up %.0f vel %.0f vz %.0f mode %d/%d crouched %d half %.0f yaw %.0f '
            .. 'stamina %.1f pelvis %.0f head %.0f montage %s\n', step.name, t, dx * math.cos(w) + dy * math.sin(w),
            -dx * math.sin(w) + dy * math.cos(w), l.Z - origin.Z, math.sqrt(v.X ^ 2 + v.Y ^ 2), v.Z, move.MovementMode,
            move.CustomMovementMode, bit(pawn.bIsCrouched), pawn.CapsuleComponent:GetScaledCapsuleHalfHeight(),
            pawn:K2_GetActorRotation().Yaw, left, pelvis.Z - l.Z, head.Z - l.Z, montage))
        ExecuteInGameThreadWithDelay(1, tick)
    end)
    if not ok then finish('error ' .. tostring(err)) end
end

S.abort, S.running = false, true
tick()
return 'running'
