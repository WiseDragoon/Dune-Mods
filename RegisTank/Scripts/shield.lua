-- The tank's shield, switched by its driver's ability key. The game gives a tank with a shield that ability, and the ability calls four
-- functions (tap: ToggleShield; hold for a second: StartRechargeShield, let go: StopRechargeShield, ActivateShield), but all four are empty
-- in this build, and a vehicle never gets the record the game's shield system works on. The system itself is whole, vehicles included. So
-- this file does what the four functions should:
--   * the record: put on the tank with the game's own script functions for it, with a full shield
--   * what is seen of it (dress): the game makes a vehicle's shield effect, and its icon with the key on the screen, only when a server
--     tells the player's game that the vehicle has a shield, so never here
--   * on and off: the request a character makes for its own shield (ServerToggleShield). All it does is mark the entity of the actor it is
--     called on, and a vehicle has one too, but no such function: the character's is called on the tank (request)
--   * recharging, which the system does for characters only: energy added while the key is held
-- Found and tried in the running game, build 27483329 (research/regis_tank.md). What it relies on is checked before every call.
local N = require('native')
local S = {}

local UTIL = '/Script/DuneSandbox.VehicleAbilitiesUtil:'
local LIBRARY = 'ShieldComponent_BlueprintAcessLibrary'
local TOGGLE = '/Script/DuneSandbox.DuneCharacter:ServerToggleShield'
local FUNC = 0xD8 -- where a UFunction keeps the address of its code
-- The record: its size and what is where in it. Its stats are 8 numbers, there three times: as made, as they are now, and a copy.
local SIZE, FIRST_LIST, STATS_TYPE, MADE, NOW, STATE, SECOND_LIST, NONE, COPY = 0xC8, 0x08, 0x18, 0x20, 0x40, 0x60, 0x70, 0x8C, 0xA8
local MOST, ENERGY = NOW + 0x18, NOW + 0x1C
local DISABLED, READY = 0, 1 -- (2 is on; a disabled shield ignores every request)
-- The game's numbers for a vehicle's shield (DA_VehicleShield): seconds to go on, to go off and to come back after aiming, the share of the
-- damage it takes, seconds to recharge, what recharging drains, energy at most and now.
local STATS = string.pack('<ffffffff', 0.2, 0.2, 1, 1, 10, 10, 500, 500)
local RECHARGE_S, TICK_MS = 10, 250

local function valid(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end
local function find(path)
    local o = StaticFindObject(path)
    if not valid(o) then error('the game has no ' .. path:match('[^.:]+$'), 0) end
    return o
end
local function put(bytes, at, new) return bytes:sub(1, at) .. new .. bytes:sub(at + #new + 1) end

local function newRecord()
    local r = put(string.rep('\0', SIZE), STATS_TYPE, N.pack(0xBC77D250, 4)) -- (the hash of the stats' type name)
    r = put(put(put(r, MADE, STATS), NOW, STATS), COPY, STATS)
    return put(put(r, STATE, string.char(READY, 1)), NONE, '\xFF\xFF\xFF\xFF')
end

-- One of the game's functions for a shield record: Get, Set or Assign. Returns whether it worked, and the record it gave.
local function ask(what, tank, record)
    local raw, params = N.call(find('/Script/DuneSandbox.Default__' .. LIBRARY), find('/Script/DuneSandbox.' .. LIBRARY .. ':Fgl' .. what .. 'ShieldComponent'),
        { WorldContextObject = N.ptr(tank), InEntityId = N.pack(tank.EntityId.m_Id), InComponent = record })
    if not raw then error('the shield record: ' .. params, 0) end
    local at = params.ReturnValue.offset
    return N.u8(raw, at) == 0, raw:sub(at - SIZE + 1, at)
end

-- The tank's record, made when it has none, and ready to be switched on.
local function record(tank)
    local ok, r = ask('Get', tank)
    if ok and (N.u64(r, FIRST_LIST) ~= 0 or N.u64(r, SECOND_LIST) ~= 0) then error('the shield record has lists in it', 0) end -- (the game's memory: not ours to give back)
    if ok and N.u8(r, STATE) ~= DISABLED then return r end
    r = ok and put(r, STATE, string.char(READY)) or newRecord()
    if not ask(ok and 'Set' or 'Assign', tank, r) then error('the tank did not take a shield record', 0) end
    return r
end

-- The tank's shield effect, made if it isn't there, with the tank's parts in its list: it puts the shield's look on what is in that list,
-- and takes it off again. By itself it only takes the chassis. The hull, the cockpit and the turret ring have shells of their own for it
-- (*ShieldMesh*). The treads' shells (Loc*) hang on points the treads don't have, all of them inside the hull, so the treads wear the look
-- themselves, as a character does; so does the weapon.
local function dressed(name) return name:find('^Tread%u') or name == 'TurretModule' or (name:find('ShieldMesh%d') and not name:find('^Loc')) end
local function dress(tank)
    if not valid(tank.m_ShieldVFXComponent) then tank:OnRep_HasShield() end
    local effect = tank.m_ShieldVFXComponent
    if not valid(effect) then error('the tank did not get its shield effect', 0) end
    local list, there = effect.SKComponents, {}
    for i = 1, #list do if valid(list[i]) then there[list[i]:GetAddress()] = true end end
    for _, entry in ipairs(tank:K2_GetComponentsByClass(find('/Script/Engine.SkeletalMeshComponent')) or {}) do
        local mesh = entry:get()
        if valid(mesh) and not there[mesh:GetAddress()] and dressed(mesh:GetFName():ToString()) then list[#list + 1] = mesh end
    end
end

-- Asks for the tank's shield to be switched. The character's function is only a jump to one of the character's own (a virtual one): that
-- one's address stands in for the jump during the call, since a jump into the tank's functions would land on another.
local own -- its address
local function request(tank)
    local fn = find(TOGGLE)
    local at = fn:GetAddress() + FUNC
    local jump = N.u64(N.read(at, 8), 0)
    if not own then
        local code = N.read(jump, 31)
        if not code or code:sub(25, 27) ~= '\x48\xFF\xA0' then error('the shield request is not the one this mod knows', 0) end -- jmp [rax + slot]
        local driver = tank:GetSeatedCharacters()[1]:get()
        local slots = N.u64(N.read(driver:GetAddress(), 8), 0)
        local body = N.u64(N.read(slots + N.u32(code, 27), 8), 0)
        local start = N.read(body, 0x60)
        if not start or not start:find('\x48\x8B.\xC8\0\0\0') then error('the shield request does not read an entity as this mod knows it', 0) end -- mov r, [r + 0xC8]
        own = body
    end
    if not N.write(at, N.pack(own)) then error('the shield request could not be made', 0) end
    local ran, raw, why = pcall(N.call, tank, fn, {})
    if not N.write(at, N.pack(jump)) then error('the shield request could not be put back', 0) end
    if not (ran and raw) then error('the shield request: ' .. tostring(ran and why or raw), 0) end
end

local charging -- { tank, loop } while the key is held
local function stop()
    local c = charging
    charging = nil
    if not c then return end
    CancelDelayedAction(c.loop)
    if valid(c.tank) then c.tank:HandleOnShieldRechargingToggled(false) end
end
local function charge(tank, guarded)
    stop()
    tank:HandleOnShieldRechargingToggled(true)
    charging = { tank = tank }
    charging.loop = LoopInGameThreadWithDelay(TICK_MS, function()
        if not charging or charging.tank ~= tank then return end
        local more
        guarded(function()
            if not valid(tank) then return end
            local r = record(tank)
            local most = N.f32(r, MOST)
            local energy = math.min(most, N.f32(r, ENERGY) + most * TICK_MS / 1000 / RECHARGE_S)
            more = ask('Set', tank, put(r, ENERGY, string.pack('<f', energy))) and energy < most
        end)
        if not more then stop() end
    end)
end

local switched = {} -- the tanks switched since the game started
local function remember(tank)
    for _, t in ipairs(switched) do if t == tank then return end end
    switched[#switched + 1] = tank
end
-- Going off, the game plays the tank's own sound for it, which ends the hum but can't be heard by itself (the user, 2026-12-22): the
-- sound of a shield that breaks is played with it.
local function switch(tank)
    local off = tank:IsShieldActive()
    dress(tank)
    request(tank)
    remember(tank)
    if not off then return end
    local sound = tank.m_AudioEvents.m_ShieldDepleted
    if valid(sound) then find('/Script/DuneSandbox.Default__DuneAudioStatics'):PlayAudioEvent(tank, sound, tank.RootComponent) end
end

-- What the four functions do, on the vehicle the player drives.
local DO = {
    ToggleShield = function(tank) record(tank) switch(tank) end,
    ActivateShield = function(tank) record(tank) if not tank:IsShieldActive() then switch(tank) end end,
    StartRechargeShield = function(tank, guarded) if tank:IsShieldActive() then switch(tank) end charge(tank, guarded) end,
    StopRechargeShield = function() stop() end,
}

-- Asked now and then: a shield taken off the tank while it was on is switched off, and its effect goes once it is off. Returns what to
-- log: whether a shield was really seen on.
function S.pass()
    local on
    for i = #switched, 1, -1 do
        local tank = switched[i]
        if not valid(tank) then table.remove(switched, i)
        else
            local active = tank:IsShieldActive()
            if tank:HasShield() then on = on or active
            elseif active then request(tank)
            else
                table.remove(switched, i)
                tank:OnRep_HasShield() -- (it takes the effect away as well)
            end
        end
    end
    return on and 'the shield is on' or nil
end

-- say(text) logs a text. The functions are hooked: their own parameter can't be read when a blueprint calls them, so the vehicle is
-- the player's. What they do waits for the end of the frame: a key press comes in the middle of one, and a request made there is lost
-- (the user's presses, 2026-12-22: asked each time, never on; the same request between two frames works).
function S.start(say)
    if not N.available() then return say('FAILED: the shield needs WiseCore, which is off or another version') end
    local function guarded(f, ...)
        local ok, why = pcall(f, ...)
        if not ok then say('FAILED: ' .. tostring(why)) end
        return ok
    end
    for name, act in pairs(DO) do
        RegisterHook(UTIL .. name, function() ExecuteInGameThread(function()
            guarded(function()
                for _, pc in ipairs(FindAllOf('DunePlayerController') or {}) do
                    local v = valid(pc) and pc.Pawn
                    if valid(v) and v:IsA(find('/Script/DuneSandbox.DuneVehicle')) and v:HasShield() then
                        act(v, guarded)
                        return say('the shield: ' .. name .. ' asked')
                    end
                end
                say('the shield: ' .. name .. ' asked, but the player drives nothing with a shield')
            end)
        end) end)
    end
end

return S
