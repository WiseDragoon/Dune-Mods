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
--   * taking hits (absorb), which the system does for characters only too: what the tank's parts lose while the shield is on is given back
--     to them and taken from the shield, which goes off when it is empty
-- Found and tried in the running game, build 27483329 (research/regis_tank.md). What it relies on is checked before every call.
local N -- WiseCore's shared native.lua (S.start)
local S = {}

local UTIL = '/Script/DuneSandbox.VehicleAbilitiesUtil:'
local LIBRARY = 'ShieldComponent_BlueprintAcessLibrary'
local TOGGLE = '/Script/DuneSandbox.DuneCharacter:ServerToggleShield'
local TANK = '/Game/Dune/Systems/Vehicles/Blueprints/GroundVehicles/BP_Tank_CHOAM.Default__BP_Tank_CHOAM_C'
local FUNC = 0xD8 -- where a UFunction keeps the address of its code
-- The record: its size and what is where in it. Its stats are 8 numbers, there three times: as made, as they are now, and a copy.
local SIZE, FIRST_LIST, STATS_TYPE, MADE, NOW, STATE, SECOND_LIST, NONE, COPY = 0xC8, 0x08, 0x18, 0x20, 0x40, 0x60, 0x70, 0x8C, 0xA8
local SHARE, MOST, ENERGY = NOW + 0x0C, NOW + 0x18, NOW + 0x1C
local DISABLED, READY = 0, 1 -- (2 is on; a disabled shield ignores every request)
-- The game's numbers for a vehicle's shield (DA_VehicleShield): seconds to go on, to go off and to come back after aiming, the share of the
-- damage it takes, seconds to recharge, what recharging drains, energy at most and now.
local STATS = string.pack('<ffffffff', 0.2, 0.2, 1, 1, 10, 10, 500, 500)
local RECHARGE_S, TICK_MS, HIT_MS = 10, 250, 200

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
local function meshes(tank)
    local out = {}
    for _, entry in ipairs(tank:K2_GetComponentsByClass(find('/Script/Engine.SkeletalMeshComponent')) or {}) do
        local mesh = entry:get()
        if valid(mesh) then out[#out + 1] = mesh end
    end
    return out
end
local function dress(tank)
    if not valid(tank.m_ShieldVFXComponent) then tank:OnRep_HasShield() end
    local effect = tank.m_ShieldVFXComponent
    if not valid(effect) then error('the tank did not get its shield effect', 0) end
    local list, there = effect.SKComponents, {}
    for i = 1, #list do if valid(list[i]) then there[list[i]:GetAddress()] = true end end
    for _, mesh in ipairs(meshes(tank)) do
        if not there[mesh:GetAddress()] and dressed(mesh:GetFName():ToString()) then list[#list + 1] = mesh end
    end
end
-- Takes the look off what still has it: it stayed on a tread when the shield was taken off the tank while on (the user, 2026-12-22).
local function undress(tank)
    for _, mesh in ipairs(meshes(tank)) do
        local look = mesh.OverlayMaterial
        if valid(look) and look:GetFName():ToString():find('^ShieldDynamicMaterialInstance') then mesh:SetOverlayMaterial(nil) end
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

-- Writes the record's energy, and draws it: the driver's display gets the right number from the game, but leaves the old one on the screen.
-- The game makes a new display each time the player sits down to drive, and the old one stays around for a while: only the visible one is drawn.
local function setEnergy(tank, r, energy)
    if not ask('Set', tank, put(r, ENERGY, string.pack('<f', energy))) then return false end
    for _, display in ipairs(FindAllOf('W_GroundVehicleHUD_C') or {}) do
        if valid(display) and display:IsVisible() and valid(display.m_ShieldBar) then display.m_ShieldBar:SetInitialValues(energy, N.f32(r, MOST)) end
    end
    return true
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
            more = setEnergy(tank, r, energy) and energy < most
        end)
        if not more then stop() end
    end)
end

local switched = {} -- the tanks switched since the game started, by address: { tank, parts as last seen with the shield on, on as last heard }
local watch
local function switch(tank)
    local on = tank:IsShieldActive()
    dress(tank)
    request(tank)
    switched[tank:GetAddress()] = switched[tank:GetAddress()] or { tank = tank, on = on }
    watch()
end

-- The sounds of going on and off, by what the shield is, however it got there: the first starts a hum that only the second ends. They are
-- a person's shield's, silent 20 m away, and the driver looks at the tank from 15 m: played from the tank's middle, as the game does, they
-- are barely heard, so they are played from its camera (the user's choice, 2026-12-22). The row file keeps them on the tank's class, in
-- slots the game doesn't play on a tank.
local ON, OFF = { 'm_ShieldHit' }, { 'm_ShieldHitMeleed', 'm_ShieldDepleted' } -- start; stop, break
local function sound(s)
    local on = s.tank:IsShieldActive()
    if on == s.on then return end
    s.on = on
    local player, events, camera = find('/Script/DuneSandbox.Default__DuneAudioStatics'), find(TANK).m_AudioEvents, s.tank.m_Camera
    for _, slot in ipairs(on and ON or OFF) do
        local event = events[slot]
        if not (valid(event) and valid(camera)) then error('no sound or no camera to play it from', 0) end
        player:PlayAudioEvent(s.tank, event, camera)
    end
end

-- The condition of the tank's parts: { rel (0 to 1), max (points) } by the part's id.
local function condition(tank)
    local items, parts = tank.m_VehicleModules.m_Items, {}
    for i = 1, #items do parts[items[i].UniqueID] = { rel = items[i].RelativeDurability, max = items[i].MaxDurability } end
    return parts
end
-- Sets parts' condition with the game's own setter, the one that is saved. It works on what the player controls, which is not the tank when
-- they are in another seat or on foot: the tank stands in for that during the call.
local cheats, pc
local function setCondition(tank, parts)
    if not (valid(pc) and valid(pc.Pawn)) then
        pc = nil
        for _, c in ipairs(FindAllOf('DunePlayerController') or {}) do if valid(c) and valid(c.Pawn) then pc = c end end
    end
    if not pc then error('no player to set the parts\' condition with', 0) end
    if not valid(cheats) then cheats = StaticConstructObject(find('/Script/DuneSandbox.DuneCheatManager'), pc) end
    local pawn = pc.Pawn
    pc.Pawn = tank
    local ok, why = pcall(function() for id, rel in pairs(parts) do cheats:SetVehicleModuleRelativeDurability(id, rel) end end)
    pc.Pawn = pawn
    if not ok then error('the parts\' condition could not be set: ' .. tostring(why), 0) end
end
-- Hits: a part's points for the shield's, by the share of the damage its stats say it takes. A part that is wrecked at once stays so.
local function absorb(s)
    local tank, was = s.tank, s.parts
    s.parts = tank:IsShieldActive() and condition(tank) or nil
    if not (was and s.parts) then return end
    local cost, hit = 0, {}
    for id, p in pairs(s.parts) do
        local lost = was[id] and p.rel > 0 and was[id].rel - p.rel or 0
        if lost > 0 then hit[id] = lost cost = cost + lost * p.max end
    end
    if cost == 0 then return end
    local r = record(tank)
    local energy = N.f32(r, ENERGY)
    cost = cost * N.f32(r, SHARE)
    local covered = math.min(1, energy / cost)
    for id, lost in pairs(hit) do
        s.parts[id].rel = s.parts[id].rel + lost * covered
        hit[id] = s.parts[id].rel
    end
    setCondition(tank, hit)
    if not setEnergy(tank, r, math.max(0, energy - cost)) then error('the shield did not take the hit', 0) end
    if covered < 1 or energy == cost then switch(tank) end
end
local watching, tell -- the loop, and what logs a failure
local function try(s, act, problem) -- (what failed once on a tank is left alone)
    if s[problem] or not valid(s.tank) then return end
    local ok, why = pcall(act, s)
    if not ok then s[problem] = true tell('FAILED: ' .. problem .. ': ' .. tostring(why)) end
end
function watch()
    watching = watching or LoopInGameThreadWithDelay(HIT_MS, function()
        for _, s in pairs(switched) do
            try(s, absorb, 'hits go through the shield')
            try(s, sound, 'the shield is not heard')
        end
    end)
end

-- What the four functions do, on the vehicle the player drives.
local DO = {
    ToggleShield = function(tank) record(tank) switch(tank) end,
    ActivateShield = function(tank) record(tank) if not tank:IsShieldActive() then switch(tank) end end,
    StartRechargeShield = function(tank, guarded) if tank:IsShieldActive() then switch(tank) end charge(tank, guarded) end,
    StopRechargeShield = function() stop() end,
}

-- Asked now and then: a shield taken off the tank while it was on is switched off, and its effect goes once it is off. The second time in
-- a row that a shield is off, so past the moment it takes to fade, nothing may look shielded. Returns what to log: whether a shield was
-- really seen on.
function S.pass()
    local on
    for at, s in pairs(switched) do
        local tank = s.tank
        if not valid(tank) then switched[at] = nil
        else
            local active = tank:IsShieldActive()
            if s.off and not active then undress(tank) end
            s.off = not active
            if tank:HasShield() then
                on = on or active
                s.bare = false
            elseif active then request(tank)
            elseif not s.bare then
                s.bare = true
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
    local ok, native = pcall(function() return dofile(NativeSharedFolder() .. '/native.lua') end)
    if not (ok and native.available()) then return say('FAILED: the shield needs WiseCore, which is off or another version') end
    N = native
    tell = say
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
