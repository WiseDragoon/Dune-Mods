-- Offline test of RegisTank/Scripts/shield.lua against a fake game: its shield system as read and tried live 2026-12-22 (build 27483329),
-- with the memory the script reads. The native helper is a stand-in (tools/native_test.lua tests the real one).
-- Run from the repository root: lua5.4 RegisTank/tests/shield_test.lua
local passed = 0
local function check(cond, what)
    if not cond then error('FAILED: ' .. tostring(what), 2) end
    passed = passed + 1
end

local JUMP, SLOT, SLOTS, BODY, WRONG = 0x500000, 0xC30, 0x600000, 0x700000, 0x710000
local memory, version = {}, true
local N = {}
function N.available() return version end
function N.pack(v, n) return string.pack('<I' .. (n or 8), v) end
function N.ptr(o) return N.pack(o:GetAddress()) end
function N.u8(b, at) return (string.unpack('<I1', b, at + 1)) end
function N.u32(b, at) return (string.unpack('<I4', b, at + 1)) end
function N.u64(b, at) return (string.unpack('<I8', b, at + 1)) end
function N.f32(b, at) return (string.unpack('<f', b, at + 1)) end
function N.read(at, n) return memory[at] and memory[at]:sub(1, n) end
function N.write(at, bytes) memory[at] = bytes return true end
function NativeSharedFolder() return 'WiseCore/Scripts/shared' end
local load = dofile
function dofile(path) if path == 'WiseCore/Scripts/shared/native.lua' then return N end return load(path) end

local nextAddress = 0x20000
local function object(fields)
    nextAddress = nextAddress + 0x1000
    local o, address = fields or {}, nextAddress
    o.IsValid = function(self) return not self.gone end
    o.GetAddress = function() return address end
    return o
end

-- the game's shield system: records by entity; a request switches a ready shield on, and one that is on off
local records, tanks, SIZE, RESULT = {}, {}, 0xC8, 0xD8
local function state(id) return N.u8(records[id], 0x60) end
local function energy(id) return N.f32(records[id], 0x5C) end
local function patch(id, at, bytes) records[id] = records[id]:sub(1, at) .. bytes .. records[id]:sub(at + #bytes + 1) end
local lib, vehicleClass, meshClass = object(), object(), object()
local toggle = object()
local FUNC = toggle:GetAddress() + 0xD8
local functions = { Get = object(), Set = object(), Assign = object() }
local gameFunctions = { ['/Script/DuneSandbox.Default__ShieldComponent_BlueprintAcessLibrary'] = lib,
    ['/Script/DuneSandbox.DuneCharacter:ServerToggleShield'] = toggle, ['/Script/DuneSandbox.DuneVehicle'] = vehicleClass,
    ['/Script/Engine.SkeletalMeshComponent'] = meshClass }
for n, f in pairs(functions) do gameFunctions['/Script/DuneSandbox.ShieldComponent_BlueprintAcessLibrary:Fgl' .. n .. 'ShieldComponent'] = f end
local played = {}
gameFunctions['/Script/DuneSandbox.Default__DuneAudioStatics'] = object({ PlayAudioEvent = function(_, actor, event, where) played[#played + 1] = { actor, event, where } end })
local kept = { m_ShieldHit = object(), m_ShieldHitMeleed = object(), m_ShieldDepleted = object() } -- the sounds the row file puts on the tank's class
gameFunctions['/Game/Dune/Systems/Vehicles/Blueprints/GroundVehicles/BP_Tank_CHOAM.Default__BP_Tank_CHOAM_C'] = object({ m_AudioEvents = kept })
-- what was heard since the last time, each from the tank's camera
local function heard(t)
    local out = {}
    for _, p in ipairs(played) do
        check(p[1] == t and p[3] == t.m_Camera, 'a sound is played on the tank, from its camera')
        for name, what in pairs({ m_ShieldHit = 'start', m_ShieldHitMeleed = 'stop', m_ShieldDepleted = 'break' }) do if p[2] == kept[name] then out[#out + 1] = what end end
    end
    played = {}
    return table.concat(out, ' ')
end
function StaticFindObject(path) return gameFunctions[path] end
local requests, faults = 0, false
local inFrame = false -- a request made in the middle of a frame is lost
function N.call(target, fn, inputs)
    if faults == 'throws' then error('the helper broke') end
    if faults then return nil, 'the call failed' end
    if fn == toggle then
        check(memory[FUNC] == N.pack(BODY), 'the request runs the character\'s own code, not the jump')
        requests = requests + 1
        local id = target.EntityId.m_Id
        if not inFrame and records[id] and state(id) > 0 then
            patch(id, 0x60, string.char(state(id) == 2 and 1 or 2))
            target.active = state(id) == 2
        end
        return '', {}
    end
    check(target == lib and #inputs.InEntityId == 8 and #inputs.WorldContextObject == 8, 'a record function gets a world and an entity')
    local id, ok, out = N.u64(inputs.InEntityId, 0), true, string.rep('\0', SIZE)
    if fn == functions.Get then
        ok, out = records[id] ~= nil, records[id] or out
    else
        check(#inputs.InComponent == SIZE, 'a whole record goes in')
        ok = (records[id] == nil) == (fn == functions.Assign)
        if ok then records[id] = inputs.InComponent end
    end
    return string.rep('\0', 16) .. out .. string.char(ok and 0 or 1), { ReturnValue = { offset = RESULT } }
end

local driver = object()
memory[driver:GetAddress()] = N.pack(SLOTS)
memory[SLOTS + SLOT] = N.pack(BODY)
memory[JUMP] = string.rep('\x90', 24) .. '\x48\xFF\xA0' .. N.pack(SLOT, 4) .. '\xCC'
memory[BODY] = '\x48\x89\x5C\x24\x10\x48\x8B\x9B\xC8\0\0\0' .. string.rep('\x90', 0x60)
memory[WRONG] = string.rep('\x90', 0x60)
memory[FUNC] = N.pack(JUMP)

local function tank(id)
    local t = object({ EntityId = { m_Id = id }, shield = true, active = false, recharging = false, m_Camera = object(),
        m_VehicleModules = { m_Items = { { UniqueID = 11, RelativeDurability = 1, MaxDurability = 1000 }, { UniqueID = 12, RelativeDurability = 0.5, MaxDurability = 4000 } } } })
    t.IsA = function(_, class) return class == vehicleClass end
    t.HasShield = function(self) return self.shield end
    t.IsShieldActive = function(self) return self.active end
    t.HandleOnShieldRechargingToggled = function(self, on) self.recharging = on end
    t.GetSeatedCharacters = function() return { { get = function() return driver end } } end
    -- its parts, and the effect the game makes for its shield, or takes away: at first only the chassis is in its list
    t.parts = {}
    for _, name in ipairs({ 'Mesh', 'Body', 'Cockpit', 'ShieldModule', 'TreadFR', 'TreadFL', 'TurretModule', 'BodyShieldMesh01', 'CockpitShieldMesh01', 'LocShieldMesh01', 'LocShieldMesh08' }) do
        t.parts[#t.parts + 1] = object({ name = name, GetFName = function(self) return { ToString = function() return self.name end } end })
    end
    t.K2_GetComponentsByClass = function(self, class)
        check(class == meshClass, 'the tank is asked for its meshes')
        local out = {}
        for i, part in ipairs(self.parts) do out[i] = { get = function() return part end } end
        return out
    end
    t.OnRep_HasShield = function(self)
        self.told = (self.told or 0) + 1
        self.m_ShieldVFXComponent = self.shield and (self.m_ShieldVFXComponent or not self.stubborn and object({ SKComponents = { self.parts[1] } })) or nil
    end
    tanks[#tanks + 1] = t
    return t
end
local controller = object()
local walker = object({ IsA = function() return false end })
local drawn -- what the driver's display shows of the shield, in percent
local function newDisplay()
    return object({ seen = true, IsVisible = function(self) return self.seen end,
        m_ShieldBar = object({ SetInitialValues = function(bar, now, most) drawn = 100 * now / most bar.drawn = drawn end }) })
end
local display, old = newDisplay(), nil
function FindAllOf(class) return class == 'DunePlayerController' and { controller } or class == 'W_GroundVehicleHUD_C' and { object({ gone = true }), display, old } or nil end
local loop, cancelled = nil, 0
local hits -- the loop that looks for hits; `loop` is the one that recharges
function LoopInGameThreadWithDelay(ms, fn)
    local l = { fn = fn, ms = ms }
    if ms == 250 then loop = l else hits = l end
    return l
end
function CancelDelayedAction(handle) if loop == handle then loop = nil cancelled = cancelled + 1 end end
local hooks = {}
local afterFrame = {}
function ExecuteInGameThread(fn) afterFrame[#afterFrame + 1] = fn end
function RegisterHook(path, fn) -- the key: in the middle of a frame, and what waits for its end after it
    hooks[path:match(':(.*)')] = function()
        inFrame = true
        fn()
        inFrame = false
        local waiting = afterFrame
        afterFrame = {}
        for _, f in ipairs(waiting) do f() end
    end
end
local logs = {}
local function say(text) logs[#logs + 1] = text end
local function last() return logs[#logs] or '' end
local function fresh()
    package.loaded.shield, hooks, logs, loop, hits = nil, {}, {}, nil, nil
    local s = dofile('RegisTank/Scripts/shield.lua')
    s.start(say)
    return s
end

-- without the helper: nothing is hooked, and it is said
version = false
fresh()
check(next(hooks) == nil and last():find('needs WiseCore', 1, true), 'no helper: no hooks, and the log says so')
version = true

local S = fresh()
check(hooks.ToggleShield and hooks.ActivateShield and hooks.StartRechargeShield and hooks.StopRechargeShield and #logs == 0, 'the four empty functions are hooked')

-- a tap
local HIGH = 0xA32A4A9E0000D252 -- (a real entity id: past what a signed number holds)
local a = tank(HIGH)
controller.Pawn = a
hooks.ToggleShield()
check(records[HIGH] and state(HIGH) == 2 and a.active and energy(HIGH) == 500 and last() == 'the shield: ToggleShield asked', 'a tap: a record is made, full, and the shield goes on')
local function covered(t)
    local out = {}
    for _, part in ipairs(t.m_ShieldVFXComponent.SKComponents) do out[#out + 1] = part.name end
    return table.concat(out, ' ')
end
local COVERED = 'Mesh TreadFR TreadFL TurretModule BodyShieldMesh01 CockpitShieldMesh01'
hits.fn()
hits.fn()
check(heard(a) == 'start', 'going on is heard, once')
check(a.told == 1 and covered(a) == COVERED, 'its effect is made, and covers the treads, the weapon and the shells, but not the shells that hang wrong: ' .. covered(a))
local r = records[HIGH]
check(N.u32(r, 0x18) == 0xBC77D250 and r:sub(0x21, 0x40) == r:sub(0x41, 0x60) and r:sub(0x21, 0x40) == r:sub(0xA9, 0xC8) and N.f32(r, 0x2C) == 1
    and N.f32(r, 0x58) == 500 and r:sub(0x8D, 0x90) == '\xFF\xFF\xFF\xFF', 'the record is the one the game took')
check(memory[FUNC] == N.pack(JUMP), 'the game\'s function is as it was')
hooks.ToggleShield()
check(state(HIGH) == 1 and not a.active, 'another tap: off')
hits.fn()
hits.fn()
check(heard(a) == 'stop break', 'and that is heard, once: the hum ends, and the shield breaks')
check(a.told == 1 and covered(a) == COVERED, 'the effect is made once, and each part is in its list once')
a.parts[5].gone = true
a.parts[#a.parts + 1] = object({ name = 'TreadFR', GetFName = a.parts[5].GetFName })
hooks.ToggleShield()
hooks.ToggleShield()
check(covered(a) == COVERED .. ' TreadFR', 'a new tread is covered too')

-- a hold: off while it recharges, a tenth of the energy per second, on when the key is let go
hooks.ToggleShield()
patch(HIGH, 0x5C, string.pack('<f', 100))
hooks.StartRechargeShield()
check(not a.active and a.recharging and loop, 'a hold: the shield goes off and recharges')
for _ = 1, 4 do loop.fn() end
check(energy(HIGH) == 150 and state(HIGH) == 1 and drawn == 30, 'one second gives 50 of the 500, and the display shows it')
hooks.StopRechargeShield()
hooks.ActivateShield()
check(not loop and not a.recharging and a.active and energy(HIGH) == 150, 'let go: recharging stops, the shield goes on with what it has')
hooks.ActivateShield()
check(a.active, 'asked to go on when it is on: it stays on')
patch(HIGH, 0x5C, string.pack('<f', 480))
hooks.StartRechargeShield()
loop.fn()
check(loop, 'not full yet')
loop.fn()
check(energy(HIGH) == 500 and not loop and not a.recharging, 'full: no more than full, and it stops')
hooks.StopRechargeShield()
hooks.StartRechargeShield()
a.gone = true
loop.fn()
check(not loop, 'the tank is gone while it recharges: it stops')
a.gone = false

-- a disabled record is made ready; one with lists is not touched
patch(HIGH, 0x60, '\0')
hooks.ToggleShield()
check(state(HIGH) == 2, 'a disabled shield is made ready and goes on')
patch(HIGH, 0x08, N.pack(0x1234))
local before, asked = records[HIGH], requests
hooks.ToggleShield()
check(records[HIGH] == before and requests == asked and last():find('has lists in it', 1, true), 'a record that holds memory of the game\'s: left alone')
patch(HIGH, 0x08, N.pack(0))

-- a shield taken off while it is on
check(S.pass() == 'the shield is on' and a.active, 'a shield that is on and there stays on, and the log says it was seen on')
hits.fn()
heard(a)
a.shield = false
check(S.pass() == nil and not a.active and a.m_ShieldVFXComponent, 'a shield that was taken off goes off, its effect still there to end')
hits.fn()
check(heard(a) == 'stop break', 'and its hum ends')
local function wear(part, name)
    part.OverlayMaterial = object({ GetFName = function() return { ToString = function() return name end } end })
    part.SetOverlayMaterial = function(self, m) self.OverlayMaterial = m end
end
S.pass()
check(not a.m_ShieldVFXComponent and a.told == 2, 'then its effect goes')
local left, torch = a.parts[6], a.parts[2]
wear(left, 'ShieldDynamicMaterialInstance_3')
wear(torch, 'MI_Highlight')
S.pass()
check(not left.OverlayMaterial and torch.OverlayMaterial, 'a tread that still looks shielded is cleaned, and no other look is touched')
check(a.told == 2, 'and the effect is taken away once')
asked = requests
hooks.ToggleShield()
S.pass()
check(requests == asked and a.told == 2 and last():find('drives nothing with a shield', 1, true), 'a tank without a shield: nothing is asked, and the log says so')
a.shield = true
hooks.ToggleShield()
wear(left, 'ShieldDynamicMaterialInstance_3')
S.pass()
S.pass()
check(left.OverlayMaterial, 'a shield that is on keeps its look')
check(a.active and covered(a) == COVERED:gsub(' TreadFR', '', 1) .. ' TreadFR', 'a shield welded on again works: ' .. covered(a))
asked = requests
a.gone = true
S.pass()
a.gone, a.shield = false, false
S.pass()
check(requests == asked, 'a tank that is gone is forgotten')
local c = tank(11)
c.stubborn = true
controller.Pawn = c
hooks.ToggleShield()
check(requests == asked and last():find('did not get its shield effect', 1, true), 'no effect: the shield is not switched on unseen, and the log says why')

-- hits: what the parts lose while the shield is on is given back, and the shield pays for it
gameFunctions['/Script/DuneSandbox.DuneCheatManager'] = object()
local set, setterFails = 0, false
function StaticConstructObject(class, owner)
    check(class == gameFunctions['/Script/DuneSandbox.DuneCheatManager'] and owner == controller, 'the setter belongs to the player')
    return object({ SetVehicleModuleRelativeDurability = function(_, id, rel)
        if setterFails then error('the game said no') end
        for _, part in ipairs(controller.Pawn.m_VehicleModules.m_Items) do if part.UniqueID == id then part.RelativeDurability = rel set = set + 1 end end
    end })
end
fresh()
local h = tank(21)
controller.Pawn = h
local one, two = h.m_VehicleModules.m_Items[1], h.m_VehicleModules.m_Items[2]
local function near(a, b) return math.abs(a - b) < 0.001 end
hooks.ToggleShield()
check(h.active and hits, 'going on starts the watch for hits')
hits.fn()
one.RelativeDurability, two.RelativeDurability = 0.9, 0.475
hits.fn()
check(near(one.RelativeDurability, 1) and near(two.RelativeDurability, 0.5) and near(energy(21), 300) and near(drawn, 60) and h.active, 'a hit of 100 points on each of two parts: both as before, 200 off the shield')
local sets = set
hits.fn()
check(set == sets and near(energy(21), 300), 'no hit: nothing')
one.RelativeDurability = 0.95
controller.Pawn = walker
hits.fn()
check(near(one.RelativeDurability, 1) and near(energy(21), 250) and controller.Pawn == walker, 'the player is not driving: the same, and they control what they did')
controller.Pawn = h
two.RelativeDurability = 0.6
hits.fn()
check(near(two.RelativeDurability, 0.6) and near(energy(21), 250), 'a part that is repaired stays repaired')
table.insert(h.m_VehicleModules.m_Items, { UniqueID = 13, RelativeDurability = 0.2, MaxDurability = 100 })
hits.fn()
check(near(energy(21), 250), 'a part that is welded on is no hit')
one.RelativeDurability = 0
hits.fn()
check(one.RelativeDurability == 0 and near(energy(21), 250), 'a part wrecked at once stays wrecked')
heard(h)
two.RelativeDurability = 0.6 - 0.125
hits.fn()
check(near(two.RelativeDurability, 0.6 - 0.0625) and energy(21) == 0 and not h.active and heard(h) == 'stop break', 'more than the shield has: it covers half, is empty, and goes off with its sound')
check(drawn == 0, 'and the display shows it empty')
hits.fn()
two.RelativeDurability = 0.4
hits.fn()
check(near(two.RelativeDurability, 0.4) and energy(21) == 0, 'off: hits go to the parts')
patch(21, 0x5C, string.pack('<f', 500))
hooks.ToggleShield()
hits.fn()
old, display = display, newDisplay()
old.seen, old.m_ShieldBar.drawn = false, nil
two.RelativeDurability = 0.375
hits.fn()
check(near(energy(21), 400) and near(display.m_ShieldBar.drawn, 80) and not old.m_ShieldBar.drawn, 'the player sat down again: the new display is drawn, not the old one')
patch(21, 0x5C, string.pack('<f', 500))
display.gone = true
two.RelativeDurability = 0.375
hits.fn()
check(near(energy(21), 400) and near(two.RelativeDurability, 0.4), 'no display: hits are taken all the same')
patch(21, 0x5C, string.pack('<f', 500))
display.gone = false
two.RelativeDurability = 0.3
setterFails = true
hits.fn()
check(last():find('FAILED: hits go through the shield: ', 1, true) and energy(21) == 500 and controller.Pawn == h, 'the setter fails: it is logged, and the shield does not pay')
local said = #logs
two.RelativeDurability = 0.2
hits.fn()
check(#logs == said, 'once')
setterFails = false

-- a sound that is not there: logged once, and the shield works all the same
heard(h)
local q = tank(8)
controller.Pawn = q
local stopped = kept.m_ShieldHitMeleed
kept.m_ShieldHitMeleed = nil
hooks.ToggleShield()
hits.fn()
check(heard(q) == 'start', 'the sound of going on is there')
hooks.ToggleShield()
hits.fn()
check(last():find('FAILED: the shield is not heard: ', 1, true) and not q.active and heard(q) == '', 'the sound of going off is not: logged')
said = #logs
hooks.ToggleShield()
hits.fn()
q.m_VehicleModules.m_Items[1].RelativeDurability = 0.9
hits.fn()
check(#logs == said + 1 and q.m_VehicleModules.m_Items[1].RelativeDurability == 1, 'once, and the shield still takes hits')
kept.m_ShieldHitMeleed = stopped

-- the request itself failing: the game's function is put back all the same
local b = tank(9)
controller.Pawn = b
hooks.ToggleShield()
local call = N.call
for _, how in ipairs({ 'fails', 'throws' }) do
    N.call = function(target, fn, inputs) faults = fn == toggle and how local x, y = call(target, fn, inputs) faults = false return x, y end
    hooks.ToggleShield()
    faults, N.call = false, call
    check(memory[FUNC] == N.pack(JUMP) and last():find('the shield request: ', 1, true), 'a request that ' .. how .. ': put back, and logged')
end

-- on foot
controller.Pawn, asked = walker, requests
hooks.ToggleShield()
check(requests == asked, 'not in a vehicle: nothing')

-- a game that changed: no call, no crash, and the log names it
for _, case in ipairs({
    { 'the jump', function() memory[JUMP] = string.rep('\x90', 31) end, 'is not the one this mod knows' },
    { 'the character\'s code', function() memory[SLOTS + SLOT] = N.pack(WRONG) end, 'does not read an entity' },
    { 'a function that is gone', function() gameFunctions['/Script/DuneSandbox.DuneCharacter:ServerToggleShield'] = nil end, 'the game has no ServerToggleShield' },
    { 'a call that fails', function() faults = true end, 'the call failed' },
}) do
    local jump, slot = memory[JUMP], memory[SLOTS + SLOT]
    fresh()
    controller.Pawn = tank(7)
    records[7] = nil
    case[2]()
    asked = requests
    hooks.ToggleShield()
    check(requests == asked and last():find(case[3], 1, true) and memory[FUNC] == N.pack(JUMP), case[1] .. ': ' .. last())
    memory[JUMP], memory[SLOTS + SLOT], faults = jump, slot, false
    gameFunctions['/Script/DuneSandbox.DuneCharacter:ServerToggleShield'] = toggle
end
print('RegisTank shield: ' .. passed .. ' checks passed')
