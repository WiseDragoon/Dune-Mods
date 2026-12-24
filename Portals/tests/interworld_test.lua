-- Offline test for Portals/Scripts/interworld.lua against a fake game: lua5.4 Portals/tests/interworld_test.lua (from the repository root).
-- The arrival maths, the request the mod makes of the game (its parameter block), the player's answer to the game's dialog and the arrival on the new map.
NativeSharedFolder = function() return 'shared' end -- WiseCore's shared Lua files are the repository's shared/ folder here
local passed, failed = 0, 0
local function check(cond, what) if cond then passed = passed + 1 else failed = failed + 1 print('FAIL: ' .. what) end end
local function near(a, b, d) return math.abs(a - b) <= (d or 0.01) end

local logs, saids = {}, {}
local function log(text) logs[#logs + 1] = text end
local function logged(pattern) for _, l in ipairs(logs) do if l:find(pattern, 1, true) then return l end end end

local nextAddress = 0x1000
local function object(t)
    t.IsValid = t.IsValid or function(self) return not self.gone end
    nextAddress = nextAddress + 0x100
    t.address = t.address or nextAddress
    t.GetAddress = t.GetAddress or function(self) return self.address end
    return t
end

-- ---- the fake game ---------------------------------------------------------------------------------------------------------
local CHARACTER = object({})
local VEHICLE = object({})
local objects = {
    ['/Script/Engine.Character'] = CHARACTER, ['/Script/DuneSandbox.DuneVehicle'] = VEHICLE,
    ['/Script/DuneSandbox.Default__DuneTravelApi'] = object({}), ['/Script/DuneSandbox.DuneTravelApi:RequestTravelByDestination'] = object({}),
}
function StaticFindObject(path) return objects[path] or object({ gone = true }) end
function FName(text) return { text = text, GetComparisonIndex = function() return 4242 end } end
local memory = 0x7f0000000000
function NativeRealloc(_, size) memory = memory + 0x1000 return memory end
local written = {}
function NativeWrite(address, hex) written[address] = hex return true end
function NativeName(index, number) if index == 4242 then return 'Overland_to_PolarCap_N1' end end
local loops, hooks = {}, {}
function LoopInGameThreadWithDelay(ms, fn) loops[#loops + 1] = { ms = ms, fn = fn } return loops[#loops] end
function RegisterHook(path, fn) hooks[path] = fn return 1, 2 end
function ExecuteInGameThread(fn) fn() end

local vehiclesInWorld = {}
function FindAllOf(cls) if cls == 'DuneVehicle' then return vehiclesInWorld end end
local controlYaw = 0
-- what a look straight down hits: the highest of the surfaces the test puts at that place, under the start of the look
local surfaces = function() return {} end
local FLOOR = object({ GetClass = function() return object({ GetFName = function() return { ToString = function() return 'BP_DuneBuildingBase_C' end } end }) end })
local kismet = object({ LineTraceSingle = function(_, _, from, to, _, _, _, _, hit)
    local best
    for _, z in ipairs(surfaces(from.X, from.Y)) do if z <= from.Z and z >= to.Z and (not best or z > best) then best = z end end
    if not best then return false end
    hit.ImpactPoint = { X = from.X, Y = from.Y, Z = best }
    hit.HitObjectHandle = { Actor = { Get = function() return FLOOR end } }
    return true
end })
objects['/Script/Engine.Default__KismetSystemLibrary'] = kismet
local pawn = object({ pos = { X = 0, Y = 0, Z = 0 }, moves = {}, refuse = 0 })
pawn.IsA = function(_, cls) return cls == CHARACTER end
pawn.K2_GetActorLocation = function(self) return self.pos end
pawn.K2_GetActorRotation = function() return { Pitch = 0, Yaw = 45, Roll = 0 } end
pawn.K2_TeleportTo = function(self, at, rot)
    if self.refuse > 0 then self.refuse = self.refuse - 1 return false end
    if self.taken and self.taken(at) then return false end
    self.pos = { X = at.X, Y = at.Y, Z = at.Z - (self.shove and self.shove(at) or 0) } -- the game pushes it out of what stands there and says it moved
    self.moves[#self.moves + 1] = { at = at, yaw = rot.Yaw }
    return true
end
local current = pawn
local pc = object({ K2_GetPawn = function() return current end, SetControlRotation = function(_, r) controlYaw = r.Yaw end })
function FindFirstOf(name) if name == 'PlayerController' then return pc end return object({ gone = true }) end

local function vehicleOf(name, x, y, z)
    local v = object({ center = { x = x, y = y, z = z }, offset = { x = 20, y = 0, z = -50 }, yaw = 10, moves = {} })
    v.IsA = function(_, cls) return cls == VEHICLE end
    v.GetClass = function() return object({ GetFName = function() return { ToString = function() return name end } end, GetSuperStruct = function() return nil end }) end
    v.GetFName = function() return { ToString = function() return name .. '_1' end } end
    v.K2_GetActorLocation = function(self) return { X = self.center.x + self.offset.x, Y = self.center.y + self.offset.y, Z = self.center.z + self.offset.z } end
    v.K2_GetActorRotation = function(self) return { Pitch = 0, Yaw = self.yaw, Roll = 0 } end
    v.GetActorBounds = function(self, _, origin, extent)
        origin.X, origin.Y, origin.Z = self.center.x, self.center.y, self.center.z
        extent.X, extent.Y, extent.Z = 200, 100, 80
    end
    v.GetSeatedCharacters = function() return {} end
    v.IsBeingHarnessed = function(self) return self.m_HarnessParent ~= nil end
    v.K2_TeleportTo = function(self, at, rot)
        if self.taken and self.taken(at) then return false end -- something stands there
        self.center = { x = at.X - self.offset.x, y = at.Y - self.offset.y, z = at.Z - self.offset.z - (self.shove and self.shove(at) or 0) }
        self.yaw = rot.Yaw
        self.moves[#self.moves + 1] = { at = at, rot = rot }
        return true
    end
    v.ctl = { Pitch = 0, Yaw = 0, Roll = 0 }
    v.GetControlRotator = function(self) return self.ctl end
    v.SetControlRotator = function(self, r) self.ctl = r end
    vehiclesInWorld[#vehiclesInWorld + 1] = v
    return v
end

local I = dofile('Portals/Scripts/interworld.lua')
local maps = dofile('Portals/Scripts/maps.lua')
local clock = 1000
I.now = function() return clock end

-- the Carrier's harness key (VehicleAbilitiesUtil:SetWantsHarnessing) records every press and release. The fake game grabs when the key comes up (grabWorks): the Carrier's cable names
-- the load at once and the load's own harness flags follow after `reelTime` seconds; a key coming up while the Carrier holds the load lets it go (the key is a toggle).
local keyCalls, grabWorks, loadOf, reeling, reelTime = {}, true, {}, {}, 0
local abilities = object({})
abilities.SetWantsHarnessing = function(_, carrier, down)
    keyCalls[#keyCalls + 1] = { carrier = carrier, down = down, at = clock }
    local load = loadOf[carrier]
    if down or not load then return end
    if load.m_HarnessParent then
        load.m_HarnessParent = nil
    elseif grabWorks then
        carrier.BP_HarnessCableComponent = object({ AttachedChildVehicle = load })
        reeling[#reeling + 1] = { load = load, carrier = carrier, at = clock + reelTime }
    end
end
objects['/Script/DuneSandbox.Default__VehicleAbilitiesUtil'] = abilities

-- the helper: a fake that records the call
local native = I.native
local calls = {}
local PARAMS = {
    PlayerController = { offset = 0, size = 8, input = true }, TravelDestinationName = { offset = 8, size = 8, input = true },
    TravelQueueUpdatedCallback = { offset = 16, size = 16, input = true }, TravelRequestResultCallback = { offset = 32, size = 16, input = true },
    Reason = { offset = 48, size = 16, input = true }, TravelDialogType = { offset = 64, size = 1, input = true }, TargetDimension = { offset = 68, size = 4, input = true },
    bRecordReturnInfo = { offset = 72, size = 1, input = true },
}
local params, blockSize, available, callFails = PARAMS, 73, true, false
native.available = function() return available end
native.params = function() return params end
native.size = function() return blockSize end
local dialogInCall = false -- the game opens its dialog inside the request, as it does (probe 33's trail)
native.call = function(api, fn, inputs)
    if callFails then return nil, 'the call failed' end
    calls[#calls + 1] = inputs
    if dialogInCall then hooks[I.DIALOG]() end
    return '', params
end

-- ---- where one comes out -------------------------------------------------------------------------------------------------------------
local fromGate = { x = 0, y = 0, z = 0, fx = 0, fy = 1, half = 384, height = 800, yaw = 90 }
local toGate = { x = 1000, y = 0, z = 50, fx = 0, fy = 1, half = 384, height = 800, yaw = 90 }
local h = { fromGate = fromGate, cross = { across = 100, up = 90, dir = 1 } }
local a = I.arrival(h, { gate = toGate }, nil)
check(near(a.x, 900) and near(a.y, 130) and near(a.z, 140) and near(a.yaw, 90), 'on foot: 130 cm out on the front, as far across and as high as he crossed, facing away')
local va, pilot = I.arrival(h, { gate = toGate }, 200)
check(near(va.x, 900) and near(va.y, 260) and near(va.z, 140), 'a vehicle of half-size 200 comes out 260 cm (size + the margin) from the plane')
check(near(pilot.x, 1000) and near(pilot.y, 660) and near(pilot.z, 150) and near(pilot.yaw, 270), 'its pilot stands beyond its nose (out + size + 200 cm), in the middle, turned toward it')
local narrow = { x = 1000, y = 0, z = 50, fx = 0, fy = 1, half = 192, height = 800, yaw = 90 }
check(near(I.arrival(h, { gate = narrow }, nil).x, 1000 - 50), 'a narrower portal keeps the same share of the width')

-- ---- the request --------------------------------------------------------------------------------------------------------------------------
local arrivals = { { name = 'Overland_to_PolarCap_E1', x = 185612, y = -100759, z = 1233 }, { name = 'Overland_to_PolarCap_N1', x = 136413, y = -192898, z = 5576 },
    { name = 'TheFacility_to_PolarCap_W1', x = 0, y = 0, z = 0 } }
local from = { id = '1 0 0', name = 'Base', gate = fromGate, map = 'Survival_1' }
local to = { id = 'PolarCap_1:7 7 7', place = '7 7 7', name = 'Ice base', map = 'PolarCap_1', label = 'Polar Sink', remote = true, gate = { x = 130000, y = -190000, z = 5000, fx = 0, fy = 1, half = 384, height = 800, yaw = 90 }, arrivals = arrivals }
local taken = {}
local function takeFuel(p, n) taken[#taken + 1] = { p = p, n = n } return n end
local trip = { from = from, to = to, cross = { across = 100, up = 90, dir = 1 } }
local fuelTake = { { portal = from, amount = 4 }, { portal = { id = '2 0 0' }, amount = 6 } }
local mapNow = 'Survival_1'
local portalsHere = {}
I.start({ log = log, say = function(t) saids[#saids + 1] = t return true end, mapKey = function() return mapNow end, portals = function() return portalsHere end, take = takeFuel })
check(loops[1] and loops[1].ms == 500 and hooks[I.ANSWER] ~= nil, 'the arrival is looked at twice a second and the dialog answer is hooked')

local started, reason = I.depart({ trip = trip, info = { vehicle = false, kind = 'player' }, loads = {}, cost = 10, take = fuelTake })
check(started == true and #calls == 1, 'a trip to another map asks the game once')
local c = calls[1]
check(#c.PlayerController == 8 and c.TravelDestinationName:sub(1, 4) == string.pack('<I4', 4242) and c.TravelDestinationName:sub(5) == '\0\0\0\0', 'the controller and the arrival point name (comparison index, no number)')
check(c.TravelQueueUpdatedCallback == string.rep('\0', 16) and c.TravelRequestResultCallback == string.rep('\0', 16) and c.TravelDialogType == '\0' and c.bRecordReturnInfo == '\0'
    and c.TargetDimension == '\0\0\0\0', 'no callbacks, dialog type 0, dimension 0, no return info')
local address, num, max = string.unpack('<I8I4I4', c.Reason)
check(num == 24 and max == 24 and written[address] and #written[address] == 96 and written[address]:sub(1, 4) == '5400' and written[address]:sub(-4) == '0000',
    'the reason is the 23 characters of "TravelDestinationVolume" and their end (24 UTF-16 units), in memory the game allocated')
check(logged('asked the game to travel to Polar Sink (arrival point Overland_to_PolarCap_N1, 70 m from the portal, 10 Spice Residue when you confirm)'),
    'the log says which arrival point (the nearest to the portal, never the dungeon\'s), how far it is from the portal, and the price')
check(I.pending() and not I.pending().confirmed, 'the trip is kept, not yet confirmed')
started, reason = I.depart({ trip = trip, info = { vehicle = false, kind = 'player' }, loads = {}, cost = 10, take = fuelTake })
check(started == false and reason:find('waiting for your answer', 1, true) and #calls == 1, 'while the dialog is open nothing is asked again')

-- an answer to some other dialog (the game's own, before ours opened) is not ours
hooks[I.ANSWER](nil, { get = function() return true end })
check(I.pending() and not I.pending().confirmed and #taken == 0, 'an answer before the game showed our dialog is left alone')
-- the player cancels
hooks[I.DIALOG]()
hooks[I.ANSWER](nil, { get = function() return false end })
check(I.pending() == nil and #taken == 0 and logged('cancelled, nothing was taken'), 'Cancel: the trip is forgotten and no fuel is taken')
-- asks again, confirms
started = I.depart({ trip = trip, info = { vehicle = false, kind = 'player' }, loads = {}, cost = 10, take = fuelTake })
check(started == true and #calls == 2, 'after Cancel it can be asked again')
hooks[I.DIALOG]()
hooks[I.ANSWER](nil, { get = function() return true end })
check(I.pending().confirmed and #taken == 2 and taken[1].n == 4 and taken[2].n == 6 and logged('confirmed; 10 Spice Residue for the trip: 4 from Base, 6 from 2 0 0'), 'Confirm: the fuel is taken from the departure map\'s consoles')
hooks[I.ANSWER](nil, { get = function() return true end })
check(#taken == 2, 'a second answer takes nothing more')
I.forget()

-- a request nobody answered (the dialog was closed some other way): a crossing a few seconds later asks again
started = I.depart({ trip = trip, info = { vehicle = false, kind = 'player' }, loads = {}, cost = 10, take = fuelTake })
hooks[I.DIALOG]()
clock = clock + 3
started, reason = I.depart({ trip = trip, info = { vehicle = false, kind = 'player' }, loads = {}, cost = 10, take = fuelTake })
check(started == false and reason:find('waiting for your answer', 1, true), 'three seconds on it is still waiting')
clock = clock + 6
local askedBefore = #calls
started = I.depart({ trip = trip, info = { vehicle = false, kind = 'player' }, loads = {}, cost = 10, take = fuelTake })
check(started == true and #calls == askedBefore + 1 and logged('got no answer'), 'nine seconds on, with no answer, it asks again instead of refusing for ever')
I.forget()
-- the game shows no dialog at all
started = I.depart({ trip = trip, info = { vehicle = false, kind = 'player' }, loads = {}, cost = 10, take = fuelTake })
saids = {}
clock = clock + 5 loops[1].fn()
check(I.pending(), 'five seconds without a dialog: still waiting')
clock = clock + 6 loops[1].fn()
check(I.pending() == nil and logged('showed no travel dialog') and saids[1] and saids[1]:find('no travel dialog', 1, true), 'ten seconds without one: the trip is forgotten and the player is told')

-- other refusals
local nopoint = { id = 'X:1', place = '1', map = 'DeepDesert_1', label = 'DeepDesert_1', remote = true, gate = to.gate, arrivals = {} }
started, reason = I.depart({ trip = { from = from, to = nopoint, cross = trip.cross }, info = { vehicle = false, kind = 'player' }, loads = {}, cost = 10, take = fuelTake })
check(started == false and reason:find('no arrival point', 1, true), 'a map whose arrival points are not known yet: nothing asked')
local callsNow = #calls
started = I.depart({ trip = trip, info = { vehicle = true, kind = 'bike', names = { 'BP_Sandbike_C' } }, loads = {}, cost = 10, take = fuelTake })
check(started == true and #calls == callsNow + 1, 'a ground vehicle is not refused: the game is asked and decides')
I.forget()
started = I.depart({ trip = trip, info = { vehicle = true, kind = 'carrier', names = { 'BP_Carrier_C' } }, loads = { { actor = object({}), names = { 'BP_Buggy_C' } } }, cost = 60, take = fuelTake })
check(started == true and #calls == callsNow + 2, 'a Carrier with a load is not refused either')
I.forget()
available = false
started, reason = I.depart({ trip = trip, info = { vehicle = false, kind = 'player' }, loads = {}, cost = 10, take = fuelTake })
check(started == false and reason:find('native helper', 1, true), 'no native helper: a sentence, nothing asked')
available = true
params = { PlayerController = PARAMS.PlayerController }
started, reason = I.depart({ trip = trip, info = { vehicle = false, kind = 'player' }, loads = {}, cost = 10, take = fuelTake })
check(started == false and reason:find('layout', 1, true), 'a changed parameter layout (a game update): nothing asked')
params = PARAMS
callFails = true
started, reason = I.depart({ trip = trip, info = { vehicle = false, kind = 'player' }, loads = {}, cost = 10, take = fuelTake })
check(started == false and reason:find('did not take', 1, true) and I.pending() == nil, 'a call that fails is not a trip')
callFails = false

-- ---- the arrival ----------------------------------------------------------------------------------------------------------------------------
local function tick(dt)
    clock = clock + dt
    for _, r in ipairs(reeling) do if r.at and clock >= r.at then r.load.m_HarnessParent = r.carrier r.at = nil end end
    loops[1].fn()
end
-- the pilot's seat: a fake that records who is seated where; `seatAnswers` is what the game says to each ask (true, or false and a reason), the last one repeats
local seatCalls, seatAnswers, seatTakes = {}, { true }, true
I.seat.enter = function(character, v)
    seatCalls[#seatCalls + 1] = { character = character, vehicle = v }
    local answer = seatAnswers[math.min(#seatCalls, #seatAnswers)]
    if answer == true then if seatTakes then current = v end return true end
    return false, answer
end
local function begin(info, loads, cost)
    calls, taken = {}, {}
    local ok2 = I.depart({ trip = trip, info = info, loads = loads or {}, cost = cost or 10, take = fuelTake })
    hooks[I.DIALOG]()
    hooks[I.ANSWER](nil, { get = function() return true end })
    return ok2
end
logs = {}
check(begin({ vehicle = false, kind = 'player' }) == true, 'a new trip, confirmed')
tick(1)
check(#pawn.moves == 0, 'still in the old map: nobody is moved')
mapNow = 'PolarCap_1'
tick(1) -- the new map is seen
tick(1)
check(#pawn.moves == 0, 'the new map was seen a moment ago: the player has to settle first')
tick(3)
check(#pawn.moves == 0, 'the destination portal is not loaded yet: nobody is moved')
local live = { id = '7 7 7', name = 'Ice base', map = 'PolarCap_1', gate = { x = 130000, y = -190000, z = 5000, fx = 0, fy = 1, half = 384, height = 800, yaw = 90 }, built = true }
portalsHere = { live, to } -- the record of the departure map's portal is "remote" and is not the live one
tick(1)
check(#pawn.moves == 0, 'the portal was only just seen: the floor round it gets a moment (2 s)')
tick(2)
check(#pawn.moves == 1 and near(pawn.moves[1].at.X, 130000 - 100) and near(pawn.moves[1].at.Y, -190000 + 130) and near(pawn.moves[1].at.Z, 5090) and near(pawn.moves[1].yaw, 90),
    'the player comes out 130 cm in front of the destination portal, where he crossed the first, facing away')
check(near(controlYaw, 90) and I.pending() == nil and logged('you came out of PolarCap_1: Ice base') == nil and logged('you came out of Polar Sink: Ice base'), 'the view is turned too, the trip is over and the log says it')
tick(5)
check(#pawn.moves == 1, 'nothing moves him again')

-- the first spot refused: a spot further out
pawn.moves, pawn.refuse = {}, 1
mapNow = 'Survival_1'
check(begin({ vehicle = false, kind = 'player' }) == true, 'another trip')
mapNow = 'PolarCap_1'
tick(1) tick(4) tick(3)
check(#pawn.moves == 1 and near(pawn.moves[1].at.Y, -190000 + 130 + 60) and logged('a spot further out'), 'a refused spot: the next one 60 cm further out')

-- the portal never loads
logs, saids = {}, {}
pawn.moves = {}
portalsHere = {}
mapNow = 'Survival_1'
check(begin({ vehicle = false, kind = 'player' }) == true, 'a trip to a portal that does not load')
mapNow = 'PolarCap_1'
tick(1) tick(30) tick(31)
check(I.pending() == nil and #pawn.moves == 0 and logged('not found in the new map after 60 s') and saids[1] and saids[1]:find('you stay where the game put you', 1, true),
    'after 60 s the player is told, nobody is moved, and the log says how far away the player is')

-- the new map never comes
logs = {}
mapNow = 'Survival_1'
check(begin({ vehicle = false, kind = 'player' }) == true, 'a trip whose map never loads')
tick(400)
check(I.pending() == nil and logged('the new map never came'), 'the trip is forgotten after five minutes')

-- not the player's character yet (a loading pawn)
portalsHere = { live }
mapNow = 'Survival_1'
pawn.moves = {}
check(begin({ vehicle = false, kind = 'player' }) == true, 'a trip, the pawn is not a character at first')
mapNow = 'PolarCap_1'
local realIsA = pawn.IsA
pawn.IsA = function() return false end
tick(1) tick(5) tick(5)
check(#pawn.moves == 0 and I.pending(), 'a pawn that is not the player\'s character is left alone')
pawn.IsA = realIsA
tick(1) tick(2.1)
check(#pawn.moves == 1, 'and moved once it is')
check(#seatCalls == 0, 'a player on foot is never seated')

-- a vehicle that came with him
logs = {}
pawn.moves = {}
local scout = vehicleOf('BP_LightOrnithopter_Choam_C', 130050, -190100, 5100)
local stranger = vehicleOf('BP_LightOrnithopter_Choam_C', 140000, -190100, 5100) -- another Scout, 100 m away
local bike = vehicleOf('BP_Sandbike_C', 130010, -190100, 5100)
mapNow = 'Survival_1'
check(begin({ vehicle = true, kind = 'scout', names = { 'BP_LightOrnithopter_Choam_C' } }) == true, 'a trip in a Scout')
mapNow = 'PolarCap_1'
tick(1) tick(4) tick(1)
check(#scout.moves == 0 and #pawn.moves == 0, 'the portal was only just seen: nobody moved')
tick(2)
check(#scout.moves == 1 and #pawn.moves == 1 and #stranger.moves == 0 and #bike.moves == 0, 'the Scout of that class nearest to the player is moved, no other vehicle, and the player')
local sm = scout.moves[1]
local turn = math.rad(90 - 10) -- the Scout stood at yaw 10 and comes out at the portal's 90: its pivot (20 cm ahead of the middle, 50 under it) turns with it
check(near(sm.at.X, 130000 - 100 + 20 * math.cos(turn)) and near(sm.at.Y, -190000 + 260 + 20 * math.sin(turn)) and near(sm.at.Z, 5000 + 90 + 15 - 50),
    'the middle of its body comes out 260 cm from the plane, as far across and as high as he crossed (+15 cm), its pivot turned with it')
check(near(scout.yaw, 90) and near(scout.ctl.Yaw, 90) and near(pawn.moves[1].at.Y, -190000 + 660) and near(pawn.moves[1].yaw, 270),
    'turned to face away from the portal with its own control rotator; the player stands beyond its nose, facing it')
check(logged('put in front of it, you are put back in it a moment later'), 'the log says he is put back in it a moment later')
check(#seatCalls == 0, 'he is not seated at once: the vehicle settles first')
tick(1)
check(#seatCalls == 1 and seatCalls[1].character == pawn and seatCalls[1].vehicle == scout, 'a second later the game is asked to seat the character in the Scout')
check(logged('seating you in BP_LightOrnithopter_Choam_C, try 1: asked, the game said yes'), 'the log says it asked')
tick(1)
check(#seatCalls == 1 and logged('you are back in BP_LightOrnithopter_Choam_C'), 'the pawn is the Scout now: that is the end of it, no second ask')
current = pawn

-- the game refuses the seat: asked three times, then he stands beside the vehicle and is told
logs, saids, seatCalls, seatAnswers = {}, {}, {}, { 'the game refused' }
pawn.moves = {}
local scout2 = vehicleOf('BP_LightOrnithopter_Choam_C', 230050, -190100, 5100)
mapNow = 'Survival_1'
check(begin({ vehicle = true, kind = 'scout', names = { 'BP_LightOrnithopter_Choam_C' } }) == true, 'a trip in a Scout, the game will refuse the seat')
mapNow = 'PolarCap_1'
tick(1) tick(4) tick(1) tick(2)
tick(1) tick(1) tick(1) tick(1)
check(#seatCalls == 3 and logged('try 3: the game refused'), 'the seat is asked for three times, a second apart')
check(logged('the game did not seat you in BP_LightOrnithopter_Choam_C after 3 tries: you stand beside it') and #saids == 1 and saids[1]:find('get in yourself', 1, true),
    'then the log and a sentence say he must get in himself')
check(I.pending() == nil, 'and nothing is left pending')
seatAnswers = { true }
current = pawn

-- the game says yes but the pawn does not change (yet): it is waited for, not asked again, and he is told only when it never happens
logs, saids, seatCalls, seatTakes = {}, {}, {}, false
local scout4 = vehicleOf('BP_LightOrnithopter_Choam_C', 430050, -190100, 5100)
mapNow = 'Survival_1'
check(begin({ vehicle = true, kind = 'scout', names = { 'BP_LightOrnithopter_Choam_C' } }) == true, 'a trip in a Scout, the game says yes to the seat but the pawn stays')
mapNow = 'PolarCap_1'
tick(1) tick(4) tick(1) tick(2)
tick(1) tick(1) tick(1) tick(1)
check(#seatCalls == 1, 'the seat is asked for once')
check(logged('the game said yes to the seat in BP_LightOrnithopter_Choam_C but you are not in it') and #saids == 1 and I.pending() == nil, 'he is told when it never happens')
seatTakes = true
current = pawn

-- he got into some other vehicle by himself before the seat was asked: nothing is asked
logs, seatCalls = {}, {}
local scout3 = vehicleOf('BP_LightOrnithopter_Choam_C', 330050, -190100, 5100)
local other = vehicleOf('BP_Sandbike_C', 330500, -190100, 5100)
mapNow = 'Survival_1'
check(begin({ vehicle = true, kind = 'scout', names = { 'BP_LightOrnithopter_Choam_C' } }) == true, 'a trip in a Scout, he gets into a bike meanwhile')
mapNow = 'PolarCap_1'
tick(1) tick(4) tick(1) tick(2)
current = other
tick(1)
check(#seatCalls == 0 and logged('you sit in another vehicle already'), 'when he sits in another vehicle by then, the seat is not asked for')
current = pawn

-- a Carrier with a load: not refused; the load is put back under it where it hung, in the Carrier's own frame
logs = {}
pawn.moves = {}
local carrierOld = vehicleOf('BP_Carrier_C', -20, 0, 1050) -- pivot (0, 0, 1000), yaw 10
local loadOld = vehicleOf('BP_Buggy_C', 80, 0, 450) -- pivot (100, 0, 400): 100 cm ahead and 600 cm below the Carrier's pivot
mapNow = 'Survival_1'
calls, taken = {}, {}
check(I.depart({ trip = trip, pawn = carrierOld, info = { vehicle = true, kind = 'carrier', names = { 'BP_Carrier_C' } }, loads = { { actor = loadOld, names = { 'BP_Buggy_C' } } },
    cost = 60, take = fuelTake }) == true, 'a trip in a Carrier that carries a Buggy')
hooks[I.DIALOG]()
hooks[I.ANSWER](nil, { get = function() return true end })
check(#taken == 2 and logged('confirmed; 60 Spice Residue'), 'the fuel is the Carrier\'s and the load\'s (the price was worked out by the caller)')
mapNow = 'PolarCap_1'
local carrierNew = vehicleOf('BP_Carrier_C', 130050, -190100, 5100)
tick(1) tick(4) tick(3)
check(#carrierNew.moves == 0, 'the Carrier is here but its load is not yet: the game brings it a moment later, so nothing is moved yet')
local loadNew = vehicleOf('BP_Buggy_C', 130200, -190100, 4500)
tick(1)
check(#carrierNew.moves == 1 and #loadNew.moves == 1, 'both are here: the Carrier is put in front of the portal and its load back under it')
local turn2 = math.rad(90 - 10)
local lm = loadNew.moves[1]
check(near(lm.at.X, carrierNew.moves[1].at.X + 100 * math.cos(turn2)) and near(lm.at.Y, carrierNew.moves[1].at.Y + 100 * math.sin(turn2)) and near(lm.at.Z, carrierNew.moves[1].at.Z - 600) and near(lm.rot.Yaw, 90),
    'the load hangs 100 cm ahead of the Carrier\'s pivot (turned with it) and 600 cm below it, facing the same way')
check(logged('carrying BP_Buggy_C: put back under the Carrier'), 'the log says it')
tick(3)
check(logged('the Carrier 2 s after:') and logged('carrying BP_Buggy_C 2 s after:'), 'two seconds later the log shows whether the harness held')

-- a load the game did not bring
logs = {}
mapNow = 'Survival_1'
check(I.depart({ trip = trip, pawn = carrierOld, info = { vehicle = true, kind = 'carrier', names = { 'BP_Carrier_C' } }, loads = { { actor = loadOld, names = { 'BP_Tanker_C' } } },
    cost = 60, take = fuelTake }) == true, 'a trip with a load that never comes')
hooks[I.DIALOG]() hooks[I.ANSWER](nil, { get = function() return true end })
mapNow = 'PolarCap_1'
tick(1) tick(4) tick(3) tick(30)
check(logged('did not come with the Carrier') and I.pending() == nil, 'after 25 s the Carrier goes on alone and the log says the load did not come')

-- the game lets go of a Carrier's load on a map change: once the pilot sits in the Carrier again the mod presses the harness key, holds it a second, lets it go
local function carrierArrives(carrierClass, loadClass, prepare, oldLoad)
    I.forget()
    vehiclesInWorld, keyCalls, loadOf, reeling = {}, {}, {}, {}
    logs, saids = {}, {}
    current = pawn
    mapNow = 'Survival_1'
    calls, taken = {}, {}
    I.depart({ trip = trip, pawn = carrierOld, info = { vehicle = true, kind = 'carrier', names = { carrierClass } }, loads = { { actor = oldLoad or loadOld, names = { loadClass } } }, cost = 60, take = fuelTake })
    hooks[I.DIALOG]() hooks[I.ANSWER](nil, { get = function() return true end })
    mapNow = 'PolarCap_1'
    local c = vehicleOf(carrierClass, 130050, -190100, 5100)
    local l = vehicleOf(loadClass, 130200, -190100, 4500)
    loadOf[c] = l
    if prepare then prepare(c, l) end
    return c, l
end
local function ticks(n, dt) for _ = 1, n do tick(dt or 0.5) end end

grabWorks, seatAnswers, seatTakes = true, { true }, true
local cA, lA = carrierArrives('BP_CarrierA_C', 'BP_BuggyA_C')
ticks(30)
check(#cA.moves == 1 and #lA.moves == 1 and current == cA, 'a Carrier with a load arrives, the load is put back under it and the pilot sits in it again')
check(#keyCalls == 2 and keyCalls[1].down == true and keyCalls[2].down == false and keyCalls[1].carrier == cA and keyCalls[2].carrier == cA,
    'the harness key goes down on the Carrier and comes up again, once')
check(keyCalls[2].at - keyCalls[1].at >= I.GRAB_HOLD, 'the key is held for a second')
check(logged('grabbing BP_BuggyA_C again, try 1') and logged('600 cm below it'), 'the log says which load is grabbed and where it hangs')
check(logged('it hangs from the Carrier again') and #saids == 0, 'the load is held after the release: the log says so and nobody is told to do it himself')
ticks(10)
check(#keyCalls == 2, 'and nothing is pressed again')

-- the game does not take the load: the key is pressed three times, then the grab is left to the pilot
grabWorks = false
local cB = carrierArrives('BP_CarrierB_C', 'BP_BuggyB_C')
ticks(60)
local downs, ups = 0, 0
for _, k in ipairs(keyCalls) do if k.down then downs = downs + 1 else ups = ups + 1 end end
check(downs == I.GRAB_TRIES and ups == I.GRAB_TRIES, 'a load that does not hold is grabbed for at most ' .. I.GRAB_TRIES .. ' tries, every press let go')
check(logged('not held after 3 tries') and #saids == 1 and saids[1]:find('grab it yourself', 1, true), 'then the log says so and the pilot is told to grab it himself')

-- the pilot cannot be seated: the key is not pressed, and after a while he is told
grabWorks, seatAnswers = true, { 'the game refused' }
carrierArrives('BP_CarrierC_C', 'BP_BuggyC_C')
ticks(60)
check(#keyCalls == 0 and logged('you are not in BP_CarrierC_C') and #saids >= 1, 'a pilot who stands beside the Carrier is not given the key: the load is left for him')
seatAnswers = { true }

-- the harness survived the trip: nothing is pressed (a press would let the load go)
local cD = carrierArrives('BP_CarrierD_C', 'BP_BuggyD_C', function(c, l) l.m_HarnessParent = c end)
ticks(30)
check(#keyCalls == 0 and logged('nothing to grab'), 'a load the Carrier holds already is left alone')

-- a load the game is still reeling up when it is looked at: the cable names it, so the key is not pressed again (a second press would let it go)
reelTime = 4
local cF, lF = carrierArrives('BP_CarrierF_C', 'BP_BuggyF_C')
ticks(60)
check(#keyCalls == 2 and lF.m_HarnessParent == cF and logged('waited for, the key is not pressed again') and logged('it hangs from the Carrier again'),
    'a load still reeling up when it is looked at is waited for: one press, one release, and it ends up held')
-- a cable that names a load that never gets held: waited for a while, then the pilot is told; still no second press
reelTime = 100000
local cG = carrierArrives('BP_CarrierG_C', 'BP_BuggyG_C')
ticks(60)
check(#keyCalls == 2 and logged('still not held after') and #saids == 1, 'a load that never gets held is waited for, then the pilot is told, and the key is pressed once')
reelTime = 0

-- a load that hung snug (its pivot where the Carrier's is) is put 300 cm under the Carrier, and the Carrier comes out higher so the load is not in the floor
local snugOld = vehicleOf('BP_SnugOld_C', -20, 0, 1050) -- the same pivot as carrierOld (0, 0, 1000)
local cH, lH = carrierArrives('BP_CarrierH_C', 'BP_BuggyH_C', nil, snugOld)
ticks(30)
check(#lH.moves == 1 and near(lH.moves[1].at.Z, cH.moves[1].at.Z - 300) and near(lH.moves[1].at.X, cH.moves[1].at.X) and near(lH.moves[1].at.Y, cH.moves[1].at.Y),
    'a snug load is put straight under the Carrier, 300 cm down, not inside it')
check(lH.moves[1].at.Z > 5000, 'and the Carrier came out high enough that it is above the floor of the portal (5000)')
local cA2 = carrierArrives('BP_CarrierA2_C', 'BP_BuggyA2_C')
ticks(30)
check(near(cA2.moves[1].at.Z - cH.moves[1].at.Z, 300), 'a load that hung 600 cm under it lifts the Carrier 300 cm more than one that hung snug')

-- the spot under the Carrier is refused: the load stays, the key is not pressed for it, the pilot is told
carrierArrives('BP_CarrierI_C', 'BP_BuggyI_C', function(c, l) l.K2_TeleportTo = function() return false end end)
ticks(40)
check(#keyCalls == 0 and logged('the move was refused') and #saids >= 1 and saids[1]:find('could not be put under the Carrier', 1, true), 'a refused spot: no key is pressed and the pilot is told')

-- the game's key function is not there: the log says the call was not taken, and after the tries the pilot is told
objects['/Script/DuneSandbox.Default__VehicleAbilitiesUtil'] = nil
carrierArrives('BP_CarrierE_C', 'BP_BuggyE_C')
ticks(60)
check(logged('harness key down (the game did not take the call)') and logged('not held after 3 tries') and #saids == 1, 'a game without the key function: the log says so and the pilot is told')
objects['/Script/DuneSandbox.Default__VehicleAbilitiesUtil'] = abilities

-- the dialog opens inside the request, before the trip is recorded: Cancel and Confirm must still count (the first live Cancel was ignored)
logs, saids = {}, {}
dialogInCall = true
mapNow = 'Survival_1'
calls, taken = {}, {}
check(I.depart({ trip = trip, info = { vehicle = false, kind = 'player' }, loads = {}, cost = 10, take = fuelTake }) == true, 'a trip whose dialog opens inside the request')
hooks[I.ANSWER](nil, { get = function() return false end })
check(logged('the travel was cancelled, nothing was taken') and I.pending() == nil and #taken == 0, 'Cancel counts: the trip is forgotten and nothing is taken')
logs = {}
check(I.depart({ trip = trip, info = { vehicle = false, kind = 'player' }, loads = {}, cost = 10, take = fuelTake }) == true, 'asked again')
hooks[I.ANSWER](nil, { get = function() return true end })
check(logged('confirmed; 10 Spice Residue') and #taken == 2, 'Confirm counts: the fuel is taken')
tick(1)
check(I.pending() ~= nil, 'and the trip is kept for the arrival')
dialogInCall = false
I.forget()

-- ---- the vehicle is never left far from its player -------------------------------------------------------------------------------------------
-- (2026-12-24: the tank was refused at Da Rift, its pilot was not: he stood at the portal and the tank 1.5 km away. The user: it must be near him, even on a roof or
-- in a side room.) The portal is at 130000, -190000, 5000, facing +Y; the game drops both at 340250, -298320.
do
    local EDGE = { X = 340250, Y = -298320, Z = 1200 }
    local function tankArrives(name, taken, body)
        I.forget()
        logs, saids, seatCalls, seatAnswers, seatTakes = {}, {}, {}, { true }, true
        current, pawn.moves, pawn.refuse, pawn.pos, pawn.taken = pawn, {}, 0, EDGE, nil
        vehiclesInWorld, portalsHere = {}, { live }
        surfaces = function() return { 5000 } end
        mapNow = 'Survival_1'
        if body then
            local old = vehicleOf(name, 0, 0, 100)
            calls = {}
            I.depart({ trip = trip, pawn = old, body = body, info = { vehicle = true, kind = 'tank', names = { name } }, loads = {}, cost = 35, take = fuelTake })
            hooks[I.DIALOG]() hooks[I.ANSWER](nil, { get = function() return true end })
            vehiclesInWorld = {}
        else
            begin({ vehicle = true, kind = 'tank', names = { name } })
        end
        local tank = vehicleOf(name, EDGE.X, EDGE.Y, EDGE.Z)
        tank.taken = taken
        mapNow = 'PolarCap_1'
        return tank
    end
    local function ticks2(n) for _ = 1, n do tick(0.5) end end
    local function fromPortal(t) return math.sqrt((t.center.x - 130000) ^ 2 + (t.center.y + 190000) ^ 2) end
    local function fromHim(t) return math.sqrt((t.center.x - pawn.pos.X) ^ 2 + (t.center.y - pawn.pos.Y) ^ 2) end
    local function atPortal() return math.abs(pawn.pos.X - 130000) < 1 and near(pawn.pos.Y, -190000 + 130) and near(pawn.pos.Z, 5100) end
    local inFront = function(at) return at.Y > -190000 and at.Y < -188000 and math.abs(at.X - 130000) < 1500 end

    -- there is room in the middle of the opening
    local t = tankArrives('BP_TankB_C', function(at) return at.Y > -200000 and at.X < 129950 end)
    ticks2(20)
    local turn3 = math.rad(90 - 10)
    check(#t.moves == 1 and near(t.moves[1].at.X, 130000 + 20 * math.cos(turn3)) and near(t.moves[1].at.Y, -190000 + 260 + 20 * math.sin(turn3)), 'something stands where he crossed: the tank comes out in the middle of the opening')
    check(#pawn.moves == 1 and logged('the middle of the opening') and logged('you came out of') and #seatCalls == 1, 'with its pilot, who is seated again, and the log says where')

    -- nothing in front of the portal is free, but the floor goes on
    t = tankArrives('BP_TankA_C', inFront)
    ticks2(30)
    check(atPortal(), 'no room for the tank in front of the portal: its player goes ahead, in the middle of the opening, a metre up')
    check(#t.moves == 1 and fromPortal(t) < 3500 and fromHim(t) > 200 + 50 and near(t.center.z, 5000 + 30 + 80 + 15, 60), 'and the tank is brought to him, on the same floor, clear of him')
    check(#seatCalls == 1 and I.pending() == nil and logged('on the same floor') and #saids == 1 and saids[1]:find('your vehicle is', 1, true), 'he is seated in it, told how far it is, and the trip is over')
    check(not logged('did not come with you') and not logged('nobody was moved'), 'the log does not say it stayed behind')

    -- there is room, but the tank went in on a slope, low: the game lifts it out of the floor (the user, 2026-12-24: "it says that there is not enough room ... and there is
    -- enough room")
    t = tankArrives('BP_TankL_C')
    t.GetActorBounds = function(self, _, origin, extent) origin.X, origin.Y, origin.Z = self.center.x, self.center.y, self.center.z extent.X, extent.Y, extent.Z = 200, 100, 260 end
    t.shove = function(at) return at.Y > -200000 and -189 or nil end
    ticks2(20)
    check(#t.moves == 1 and #pawn.moves == 1 and #saids == 0 and not logged('no room for') and logged('put in front of it') and #seatCalls == 1,
        'the game lifts the tank out of the floor: that is in front of the portal, and nobody is told there is no room')

    -- the same walls, but the game does not refuse: it pushes the tank out of them, 8 m down, and says it moved (the user, 2026-12-24)
    t = tankArrives('BP_TankP_C')
    t.shove = function(at) return inFront(at) and 835 or nil end
    ticks2(30)
    check(atPortal() and fromPortal(t) < 3500 and near(t.center.z, 5000 + 30 + 80 + 15, 60) and #seatCalls == 1 and logged('on the same floor'),
        'a tank the game pushes under the floor is not left there: it is brought to a free place on the floor')
    check(logged('something stands there (the game put it -835 cm higher and 0 cm aside)'), 'and the log says how far the game pushed it')

    -- every place on the floor is taken: a roof 20 m to the side
    t = tankArrives('BP_TankR_C', function(at) return at.Y > -200000 and at.Z < 5700 end)
    surfaces = function(x) return x > 131500 and { 5000, 5900 } or { 5000 } end
    ticks2(40)
    check(atPortal() and #t.moves == 1 and t.center.z > 5900 and t.center.x > 131500 and fromPortal(t) < 6500, 'only a roof is free: it is put on the roof')
    check(logged('higher or lower') and #seatCalls == 1, 'and he is seated in it')

    -- under the open sky only (a tower 60 m high)
    t = tankArrives('BP_TankS_C', function(at) return at.Y > -200000 and at.Z < 10000 end)
    surfaces = function() return { 5000, 11000 } end
    ticks2(60)
    check(#t.moves == 1 and t.center.z > 11000 and logged('on top of what is there'), 'then the first surface under the open sky')

    -- nowhere at all: he goes back to it
    t = tankArrives('BP_TankN_C', function(at) return at.Y > -200000 end)
    ticks2(80)
    check(#t.moves == 0 and near(pawn.pos.X, EDGE.X) and near(pawn.pos.Y, EDGE.Y) and I.pending() == nil, 'no place anywhere: he is put back beside it, never left without it')
    check(logged('no place for BP_TankN_C within 60 m') and saids[1]:find('you are both where the game put you', 1, true), 'and is told')

    -- the pilot's own spot is refused beyond its nose: the tank waits for him where the game put it, then it is brought
    t = tankArrives('BP_TankC_C')
    pawn.refuse = 4
    ticks2(30)
    check(#t.moves == 3 and near(t.moves[2].at.X, EDGE.X + 20) and near(t.moves[2].at.Y, EDGE.Y) and atPortal() and fromPortal(t) < 3500 and #seatCalls == 1, 'no room for the pilot beyond its nose: he goes ahead, the tank is brought')

    -- it comes late; and it never comes
    t = tankArrives('BP_TankD_C')
    vehiclesInWorld = {}
    ticks2(80)
    check(atPortal() and I.pending() ~= nil, 'the tank is not there after 25 s: he goes ahead')
    vehiclesInWorld = { t }
    ticks2(4)
    check(#t.moves == 1 and fromPortal(t) < 3500 and I.pending() == nil, 'it comes later, where he landed, and is brought to him')
    t = tankArrives('BP_TankE_C')
    vehiclesInWorld = {}
    ticks2(200)
    check(atPortal() and I.pending() == nil and logged('did not come with you') and #saids == 1, 'it never comes: he is told once, and the trip is over')

    -- he sits in it already
    t = tankArrives('BP_TankF_C', inFront)
    current = t
    ticks2(30)
    check(#t.moves == 1 and #pawn.moves == 0 and fromPortal(t) < 3500 and #seatCalls == 0 and I.pending() == nil, 'he sits in it: both are put near the portal, nobody is seated')

    -- the game dropped it on its nose: its size is the one measured when it went in
    t = tankArrives('BP_TankG_C', nil, { cx = 0, cy = 0, cz = 100, ox = 20, oy = 0, oz = -50, radius = 700, ez = 250, source = 'bounds' })
    t.K2_GetActorRotation = function(self) return { Pitch = #self.moves == 0 and 67 or 0, Yaw = 10, Roll = 0 } end
    t.GetActorBounds = function(_, _, origin, extent) origin.X, origin.Y, origin.Z = EDGE.X, EDGE.Y, EDGE.Z + 400 extent.X, extent.Y, extent.Z = 300, 300, 700 end
    ticks2(20)
    check(#t.moves == 1 and near(t.moves[1].at.Y, -190000 + 760 + 20 * math.sin(turn3)) and near(t.moves[1].at.Z, 5000 + 0.7 * 250 + 15 - 50), 'standing on its nose here, it comes out as far out and as high as its own size asks')

    -- he gets into another vehicle while it is looked for: that one is left alone
    t = tankArrives('BP_TankI_C', function(at) return at.Y > -200000 and at.Z < 5700 end)
    surfaces = function(x) return x > 131500 and { 5000, 5900 } or { 5000 } end
    ticks2(14)
    local other = vehicleOf('BP_Buggy_CHOAM_C', 130000, -189870, 5100)
    current = other
    ticks2(40)
    check(#other.moves == 0 and #t.moves == 1 and #seatCalls == 0 and logged('you sit in another vehicle already'), 'he got into a buggy meanwhile: the buggy stays, the tank is brought, nobody is seated')

    -- he leaves the map while it is looked for
    t = tankArrives('BP_TankH_C', function(at) return at.Y > -200000 end)
    ticks2(14)
    check(I.pending() ~= nil and I.pending().fetching ~= nil, 'a place is being looked for')
    mapNow = 'Survival_1'
    ticks2(1)
    check(I.pending() == nil, 'he leaves the map: the arrival is forgotten')

    -- on foot, something stands in front of the portal
    I.forget()
    logs, saids, vehiclesInWorld, current, pawn.moves, pawn.pos = {}, {}, {}, pawn, {}, EDGE
    mapNow = 'Survival_1'
    begin({ vehicle = false, kind = 'player' })
    pawn.taken = inFront
    mapNow = 'PolarCap_1'
    ticks2(20)
    check(#pawn.moves == 1 and math.abs(pawn.pos.X - 130000) + math.abs(pawn.pos.Y + 190000) < 5000 and I.pending() == nil and logged('on the same floor'), 'a player on foot is put on a free place near it too')

    I.forget()
    current, pawn.refuse, pawn.taken, surfaces = pawn, 0, nil, function() return {} end
end

-- ---- the ground at the portal is not loaded yet (hold.lua; here a fake that says busy until the test lets go) ----------------------------------
do
    local arrivedWith, busy = {}, false
    I.hold = { busy = function() return busy end, arrived = function(actors, place, title) arrivedWith[#arrivedWith + 1] = { actors = actors, place = place, title = title } busy = true return true end }
    grabWorks, seatAnswers, seatTakes, reelTime, seatCalls = true, { true }, true, 0, {}
    pawn.moves = {}
    local c, l = carrierArrives('BP_CarrierZ_C', 'BP_BuggyZ_C')
    ticks(60)
    check(#c.moves == 1 and #l.moves == 1 and #arrivedWith == 1, 'the Carrier, its load and the player are put at the portal once, then held')
    local h = arrivedWith[1]
    check(#h.actors == 3 and h.actors[1] == c and h.actors[2] == pawn and h.actors[3] == l and h.title == 'Polar Sink: Ice base', 'all three are held')
    check(h.place.floor == live.gate.z and h.place.radius == 200 and near(h.place.y, live.gate.y + 260), 'over the ground round the Carrier')
    check(#seatCalls == 0 and #keyCalls == 0 and #saids == 0, 'while they are held nobody is seated, no key is pressed and nobody is told to do it himself')
    busy = false
    ticks(1)
    check(#seatCalls == 0, 'let go: the vehicle settles first')
    ticks(30)
    check(#seatCalls == 1 and current == c and #keyCalls == 2 and logged('it hangs from the Carrier again'), 'then the pilot is seated and the load is taken up again')
    -- on foot
    I.forget()
    arrivedWith, busy, current, pawn.moves, vehiclesInWorld = {}, false, pawn, {}, {}
    mapNow = 'Survival_1'
    begin({ vehicle = false, kind = 'player' })
    mapNow = 'PolarCap_1'
    ticks(20)
    check(#pawn.moves == 1 and #arrivedWith == 1 and #arrivedWith[1].actors == 1 and arrivedWith[1].actors[1] == pawn and arrivedWith[1].place.radius == I.WALKER, 'a player on foot is held too')
    I.hold = nil
end

print(string.format('Portals interworld tests: %d checks passed%s', passed, failed > 0 and (', ' .. failed .. ' FAILED') or ''))
if failed > 0 then for _, l in ipairs(logs) do print('  log: ' .. l) end os.exit(1) end
return passed
