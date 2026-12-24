-- Offline test for Portals/Scripts/hold.lua and trace.lua against a fake game: lua5.4 Portals/tests/hold_test.lua (from the repository root).
-- The fake world has a building floor and terrain that loads when the test says so; what is held falls a little every frame, as in the game.
local passed, failed = 0, 0
local function check(cond, what) if cond then passed = passed + 1 else failed = failed + 1 print('FAIL: ' .. what) end end
local function near(a, b, d) return math.abs(a - b) <= (d or 0.01) end

local logs, saids = {}, {}
local function logged(pattern) for _, l in ipairs(logs) do if l:find(pattern, 1, true) then return l end end end
local address = 0x1000
local function object(t)
    t.IsValid = t.IsValid or function(self) return not self.gone end
    address = address + 0x100
    t.address = address
    t.GetAddress = function(self) return self.address end
    return t
end
local function class(name) return object({ GetFName = function() return { ToString = function() return name end } end, GetSuperStruct = function() return nil end }) end
local function thing(name) local c = class(name) return object({ GetClass = function() return c end }) end

-- ---- the fake game ------------------------------------------------------------------------------------------------
local VEHICLE = object({})
local now = 100
local FLOOR, TERRAIN, ROCK = thing('BP_DuneBuildingBase_C'), thing('LandscapeStreamingProxy'), thing('StaticMeshActor')
-- the floor covers x < 0 at z 0; the terrain lies at z -180 everywhere once it is loaded; a rock may lie deep under it all
local terrain, rock, floors, traceFails, traces = false, nil, true, false, 0
local below -- a second layer of terrain, at this height under the first (the user's Garage has one 50 m down)
local cellar -- a lower floor of the base, at this height under x > 1000 (it sticks out of the terrain there)
local kismet = object({})
function kismet:LineTraceSingle(_, from, to, channel, _, ignore, _, hit)
    traces = traces + 1
    if traceFails then error('another signature') end
    local best, z
    local function under(what, at) if from.Z >= at and to.Z <= at and (not z or at > z) then best, z = what, at end end
    if floors and from.X < 0 then under(FLOOR, type(floors) == 'number' and floors or 0) end
    if terrain and not (cellar and from.X > 1000) then under(TERRAIN, -180) end
    if cellar and from.X > 1000 then under(FLOOR, cellar) end
    if below then under(TERRAIN, below) end
    if rock then under(ROCK, rock) end
    if not best then return false end
    hit.ImpactPoint = { X = from.X, Y = from.Y, Z = z }
    hit.HitObjectHandle = { Actor = { Get = function() return best end } }
    return true
end
local objects = { ['/Script/Engine.Default__KismetSystemLibrary'] = kismet, ['/Script/DuneSandbox.DuneVehicle'] = VEHICLE,
    ['/Script/Engine.Default__GameplayStatics'] = object({ GetRealTimeSeconds = function() return now end }) }
function StaticFindObject(path) return objects[path] or object({ gone = true }) end
local current
local pc = object({ K2_GetPawn = function() return current end })
function FindFirstOf(name) if name == 'PlayerController' then return pc end return object({ gone = true }) end
local loops = {}
function LoopInGameThreadWithDelay(ms, fn) loops[#loops + 1] = { ms = ms, fn = fn } return loops[#loops] end
function CancelDelayedAction(l) l.cancelled = true end
local function running() local n = 0 for _, l in ipairs(loops) do if not l.cancelled then n = n + 1 end end return n end

local function tank(x, y, z)
    local v = object({ pos = { X = x, Y = y, Z = z }, rot = { Pitch = 1, Yaw = 80, Roll = 2 }, moves = 0 })
    v.driver = object({ collision = true })
    v.driver.GetActorEnableCollision = function(self) return self.collision end
    v.driver.SetActorEnableCollision = function(self, on) self.collision = on end
    v.IsA = function(_, c) return c == VEHICLE end
    v.K2_GetActorLocation = function(self) return self.pos end
    v.K2_GetActorRotation = function(self) return self.rot end
    v.GetSeatedCharacters = function(self) return { self.driver } end
    v.K2_TeleportTo = function(self, at, rot)
        if self.driver.collision or self.refuse then return false end
        self.pos, self.rot, self.moves = { X = at.X, Y = at.Y, Z = at.Z }, rot, self.moves + 1
        return true
    end
    return v
end
local function walker()
    local move = object({ MovementMode = 1, set = {} })
    move.SetMovementMode = function(self, mode) self.MovementMode = mode self.set[#self.set + 1] = mode end
    return object({ CharacterMovement = move, IsA = function() return false end })
end
local falling = {} -- what falls when nothing keeps it
local drop, drive = 5, 1 -- cm a frame: how fast it falls, and how fast it drives
local function frame(dt)
    now = now + (dt or 0.02)
    for _, v in ipairs(falling) do
        if not (v.CharacterMovement and v.CharacterMovement.MovementMode == 0) then v.pos = { X = v.pos.X + drive, Y = v.pos.Y, Z = v.pos.Z - drop } end
    end
    for _, l in ipairs(loops) do if not l.cancelled then l.fn() end end
end
local function frames(seconds) for _ = 1, math.floor(seconds / 0.02 + 0.5) do frame() end end

local H = dofile('Portals/Scripts/hold.lua')
H.start({ log = function(t) logs[#logs + 1] = t end, say = function(t) saids[#saids + 1] = t return true end })
local function fresh() logs, saids, loops, falling, terrain, rock, floors, traceFails, below, drop, drive = {}, {}, {}, {}, false, nil, true, false, nil, 5, 1 H.forget() end
local place = { x = 0, y = 0, z = 120, radius = 700, floor = 0 }

-- ---- the ground is there: nothing is held ---------------------------------------------------------------------------
fresh()
terrain = true
local t = tank(0, 0, 100)
check(H.arrived({ t }, place, 'Garage') == false and not H.busy() and t.moves == 0 and #loops == 1, 'floor and terrain are loaded: nothing is held, it is only watched')
frames(H.WATCH + 0.2)
check(running() == 0 and t.moves == 0, 'nothing falls: the watch ends')
terrain = false
check(H.arrived({ t }, { x = -5000, y = 0, z = 120, radius = 700, floor = 0 }, 'Garage') == false, 'a floor under it all: the terrain need not be there')
check(H.arrived({ t }, { x = -1000, y = 0, z = 120, radius = 700, floor = 0 }, 'Garage') == true, 'a floor under it, but none where it drives on to: held')
H.forget()
terrain, cellar = true, -400
check(H.arrived({ t }, place, 'Garage') == false and logged('Garage: not held, the ground is there (under it: ') and logged('BP_DuneBuildingBase_C 4 m down'),
    'a lower floor of the base 4 m down among loaded terrain: not held (the user\'s Garage, 2026-12-23)')
terrain, floors = false, false
check(H.arrived({ t }, { x = 3000, y = 0, z = 120, radius = 700, floor = 0 }, 'Garage') == true, 'only a lower floor and no terrain anywhere: it may be under terrain still to come, held')
H.forget()
cellar, rock, floors = nil, nil, true
traceFails = true
check(H.arrived({ t }, place, 'Garage') == false and not H.busy(), 'the game does not answer the trace: nothing is held on a guess')

-- ---- half floor, half terrain that is not loaded (the user's Garage) --------------------------------------------------
fresh()
falling = { t }
current = t
check(H.arrived({ t }, place, 'Garage') == true and H.busy(), 'terrain that is not loaded: the tank is held')
check(logged('Garage: the ground is not loaded yet (under it: ') and logged('nothing') and logged('BP_DuneBuildingBase_C'), 'the log says what is under it')
check(loops[1].ms == 1, 'every frame')
frames(0.5)
check(near(t.pos.X, 0) and near(t.pos.Z, 100) and t.rot.Yaw == 80 and t.rot.Pitch == 1 and t.rot.Roll == 2, 'it stays where it came out, turned the same')
check(t.driver.collision == true and #saids == 0, 'its driver keeps his collision, and nothing is said for half a second')
frames(1)
check(#saids == 1 and saids[1] == 'Garage: waiting for the ground to load', 'after a second the player is told why')
frames(2)
check(#saids == 1 and H.busy(), 'once')
terrain = true
frames(0.2)
check(H.busy(), 'the terrain is there: a moment longer')
terrain = false
frames(0.2)
terrain = true
frames(0.3)
check(H.busy(), 'the moment starts again when the terrain was not there after all')
frames(0.3)
check(not H.busy() and logged('the ground is there, let go after'), 'then it is let go')
local moves = t.moves
frames(H.WATCH + 0.2)
check(t.moves == moves and running() == 0, 'nothing moves it any more, and the loop ends')

-- ---- a player on foot -------------------------------------------------------------------------------------------------
fresh()
local man = walker()
current = man
check(H.arrived({ man }, { x = 0, y = 0, z = 100, radius = 50, floor = 0 }, 'Garage') == true and man.CharacterMovement.MovementMode == 0, 'a player on foot: his movement is off')
man.CharacterMovement.MovementMode = 3 -- the game gives it back while he is held
frame()
check(man.CharacterMovement.MovementMode == 0, 'and stays off')
terrain = true
frames(1)
check(not H.busy() and man.CharacterMovement.MovementMode == 3, 'let go he falls the last bit, and the game lands him')

-- in a vehicle by then: his movement is the vehicle's business
fresh()
check(H.arrived({ t, man }, place, 'Garage') == true, 'a tank and its driver beside it, after a map trip')
current = t
terrain = true
man.CharacterMovement.set = {}
frames(1)
check(not H.busy() and #man.CharacterMovement.set == 0, 'a character that is no longer the player\'s pawn is left alone')

-- ---- ground that never comes --------------------------------------------------------------------------------------------
fresh()
current = t
H.arrived({ t }, place, 'Garage')
frames(H.LONGEST - 1)
check(H.busy(), 'nothing under it for 19 s: still held')
frames(1.5)
check(not H.busy() and logged('the ground did not load, let go after 20'), 'after 20 s it is let go, and the log says so')

-- something deep under it that is not terrain: a rock the portal stands over, or what lies under terrain that is not loaded
fresh()
rock = -4000
H.arrived({ t }, place, 'Garage')
check(logged('StaticMeshActor 40 m down'), 'the log names it and how deep it is')
frames(H.LONGEST_DEEP - 1)
check(H.busy(), 'waited for, five seconds on')
frames(1.5)
check(not H.busy() and logged('the ground did not load, let go after 6'), 'but not for long')
fresh()
rock = -250
check(H.arrived({ t }, place, 'Garage') == false, 'a rock just under the floor is ground')

-- terrain far down: a portal at the edge of a cliff
fresh()
terrain = true
local cliff = { x = -1000, y = 0, z = 30120, radius = 700, floor = 30000 }
floors = 30000
check(H.arrived({ t }, cliff, 'Tower') == false and logged('LandscapeStreamingProxy 302 m down'), 'a floor under it and the terrain 300 m down further out: not held')
fresh()
terrain, floors = true, false
t.pos = { X = 0, Y = 0, Z = 30100 }
check(H.arrived({ t }, { x = 0, y = 0, z = 30120, radius = 700, floor = 30000 }, 'Tower') == true, 'terrain 300 m down right under it: there may be terrain still to come over it')
frames(H.LONGEST_DEEP + 0.5)
check(not H.busy(), 'but it is not waited for long')

-- ---- terrain over terrain: the user's Garage on 2026-12-24 (the lower layer was there first, the tank was let go and fell) -------------------------
fresh()
current = t
t.pos = { X = 0, Y = 0, Z = 100 }
falling = { t }
drop, drive = 30, 0 -- 15 m/s
check(H.arrived({ t }, place, 'Garage') == true, 'nothing is loaded: held')
below = -5100
frames(3)
check(H.busy() and near(t.pos.Z, 100), 'only the lower layer of terrain is there, 51 m down: still held')
terrain = true
frames(0.6)
check(not H.busy() and logged('the ground is there, let go after') and not logged('down: put back'), 'the upper layer is there: let go')
H.forget()

-- it comes later than it is waited for: the tank falls, and is put back
fresh()
t.pos, t.rot = { X = 0, Y = 0, Z = 100 }, { Pitch = 1, Yaw = 80, Roll = 2 }
falling, below, drop, drive = { t }, -5100, 30, 0
H.arrived({ t }, place, 'Garage')
check(logged('LandscapeStreamingProxy 51 m down'), 'the log says how deep the terrain is')
frames(H.LONGEST_DEEP + 0.2)
check(not H.busy() and t.pos.Z < 100, 'let go after six seconds: it falls')
frames(1.5)
check(not H.busy() and t.pos.Z < -1000, 'nothing is over it yet: it may be going down a cliff, left alone')
t.pos = { X = 0, Y = 0, Z = -5000 }
drop = 0
frames(6)
check(not H.busy() and running() == 1, 'it lies on the lower layer, still watched')
terrain = true
frames(0.2)
terrain, drop = false, 30 -- and gone again: it does not count yet
check(H.busy() and near(t.pos.X, 0) and near(t.pos.Z, 100) and t.rot.Yaw == 80 and logged('Garage: fell through the ground, 50 m down: put back and held again'), 'the upper layer has come over it: it is put back, turned as it was')
check(t.driver.collision == true and saids[#saids] == 'Garage: put back, waiting for the ground to load', 'its driver with it, who is told')
frames(4)
check(H.busy() and near(t.pos.Z, 100), 'this time the lower layer does not let it go')
terrain = true
frames(1.5)
check(H.busy(), 'nor the upper one at once')
frames(0.8)
check(not H.busy() and logged('the ground is there, let go after'), 'but two seconds later')

-- the terrain is seen, and the tank falls through it all the same
fresh()
t.pos = { X = 0, Y = 0, Z = 100 }
falling, terrain, drop, drive = { t }, true, 30, 0
check(H.arrived({ t }, place, 'Garage') == false, 'the terrain is seen: not held')
frames(0.9)
check(H.busy() and near(t.pos.Z, 100) and logged('fell through the ground'), 'it falls through it: put back and held')
drop = 0 -- and now the game has it
frames(H.SETTLE_AGAIN + 0.2)
check(not H.busy() and near(t.pos.Z, 100), 'let go two seconds later, and it stands')
frames(H.WATCH + 0.2)
check(running() == 0, 'and the watch ends')

-- it never holds: not for ever
fresh()
t.pos = { X = 0, Y = 0, Z = 100 }
falling, terrain, drop, drive = { t }, true, 30, 0
H.arrived({ t }, place, 'Garage')
frames((H.SETTLE_AGAIN + 2) * (H.PUT_BACK + 1))
check(not H.busy() and running() == 0 and logged('put back 3 times already, left there'), 'after three times it is left there')

-- the lower layer comes late: the six seconds count from then
fresh()
t.pos = { X = 0, Y = 0, Z = 100 }
falling, drop, drive = { t }, 30, 0
H.arrived({ t }, place, 'Garage')
frames(5)
below = -5100
frames(4)
check(H.busy() and near(t.pos.Z, 100), 'nine seconds after it came out it is still held')
terrain = true
frames(0.6)
check(not H.busy() and logged('the ground is there, let go after'), 'and the upper layer is not missed')

-- a fall that is not one through the ground
fresh()
t.pos = { X = -1000, Y = 0, Z = 100 }
falling, terrain, floors, drop, drive = { t }, true, true, 30, 40
H.arrived({ t }, { x = -1000, y = 0, z = 120, radius = 700, floor = 0 }, 'Garage')
frames(1.5)
check(not H.busy() and not logged('fell through'), 'it drove away and is far down by now: left alone')
fresh()
floors = -1100 -- a shaft in front of the portal: nothing over what goes down it
t.pos = { X = -1000, Y = 0, Z = 100 }
falling, drop, drive = { t }, 30, 0
local g = H.ground
H.ground = function() return { none = 0, deep = 0, spots = 9, text = 'a lift' } end
H.arrived({ t }, { x = -1000, y = 0, z = 120, radius = 700, floor = 0 }, 'Garage')
frames(0.9)
check(not H.busy() and not logged('fell through') and t.pos.Z < -1000, 'nothing solid over it, and it was not held: it went down by itself')
H.ground = g

-- on foot, and the driver who is seated by then
fresh()
local man2 = walker()
man2.pos, man2.rot = { X = 0, Y = 0, Z = 90 }, { Pitch = 0, Yaw = 10, Roll = 0 }
man2.K2_GetActorLocation = function(self) return self.pos end
man2.K2_GetActorRotation = function(self) return self.rot end
man2.K2_TeleportTo = function(self, at) self.pos, self.moved = at, true return true end
current, terrain, falling, drop, drive = man2, true, { man2 }, 30, 0
H.arrived({ man2 }, { x = 0, y = 0, z = 100, radius = 50, floor = 0 }, 'Garage')
frames(0.9)
check(H.busy() and man2.pos.Z == 90 and man2.CharacterMovement.MovementMode == 0, 'a player who falls through is put back, his movement off')
fresh()
t.pos, man2.pos, man2.moved = { X = 0, Y = 0, Z = 100 }, { X = 0, Y = 0, Z = 90 }, nil
current, terrain, falling, drop, drive = t, true, { t, man2 }, 30, 0
man2.CharacterMovement.set = {}
H.arrived({ t, man2 }, place, 'Garage')
frames(0.9)
check(H.busy() and near(t.pos.Z, 100) and not man2.moved and #man2.CharacterMovement.set == 0, 'the tank falls with its driver in it: the tank is put back, the driver is left to his seat')

-- ---- leaving, refusals, errors ----------------------------------------------------------------------------------------------
fresh()
current = t
t.pos = { X = 0, Y = 0, Z = 100 }
H.arrived({ t }, place, 'Garage')
t.gone = true
frame()
check(not H.busy() and running() == 0, 'the vehicle is gone: the hold ends')
t.gone = nil
H.arrived({ t }, place, 'Garage')
H.forget()
check(not H.busy() and running() == 0, 'the map is left: the hold ends')

fresh()
falling = { t }
t.refuse = true
H.arrived({ t }, place, 'Garage')
frames(0.2)
t.refuse = nil
terrain = true
frames(1)
check(not H.busy() and logged('moves refused'), 'refused moves are counted in the log')

fresh()
current = man
man.CharacterMovement.MovementMode = 1
H.arrived({ man }, place, 'Garage')
local real = H.ground
H.ground = function() error('broken') end
frames(0.3)
H.ground = real
check(not H.busy() and running() == 0 and man.CharacterMovement.MovementMode == 3 and logged('error in the hold'), 'an error lets the player go: he is never left unable to move')

print(string.format('Portals hold tests: %d checks passed%s', passed, failed > 0 and (', ' .. failed .. ' FAILED') or ''))
os.exit(failed == 0)
