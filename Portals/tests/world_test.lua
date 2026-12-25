-- Offline test for Portals/Scripts/world.lua, opening.lua and shield.lua through consoles.lua, against a fake game: lua5.4
-- Portals/tests/world_test.lua (from the repository root). Pillars, arcs and consoles stand about; the box sweep, the power circuits and the
-- spawned shield are fakes that record what the mod asked of them.
NativeSharedFolder = function() return 'shared' end -- WiseCore's shared Lua files are the repository's shared/ folder here
local passed, failed = 0, 0
local function check(cond, what) if cond then passed = passed + 1 else failed = failed + 1 print('FAIL: ' .. what) end end
local function near(a, b, d) return math.abs(a - b) <= (d or 0.01) end

local logs = {}
local function log(text) logs[#logs + 1] = text end
local function logged(pattern) for _, l in ipairs(logs) do if l:find(pattern, 1, true) then return l end end end

local nextAddress = 0x1000
local function addr() nextAddress = nextAddress + 0x100 return nextAddress end
local function object(t)
    t.IsValid = t.IsValid or function(self) return not self.gone end
    t.address = t.address or addr()
    t.GetAddress = t.GetAddress or function(self) return self.address end
    return t
end
local function text(s) return { text = s, ToString = function(self) return self.text end } end
function FText(s) return text(s) end
function FName(s) return { text = s } end

-- interaction classes (the prompt module wants them to exist)
local classes = {}
for _, path in ipairs({ '/Script/DuneSandbox.PetAnimalInteraction', '/Script/DuneSandbox.StoragePlaceableQuickDepositInteraction',
    '/Script/DuneSandbox.EnterTurretSeatInteraction', '/Game/Dune/Characters/Player/Interactions/Objects/BP_OpenPlaceableGUISecondaryInteraction.BP_OpenPlaceableGUISecondaryInteraction_C' }) do
    classes[path] = object({})
end

-- the engine
local objects = {}
local PAWN = object({})
local shieldMesh = object({})
local shieldClass = object({})
local traceCalls, traceHits = {}, {}
local kismet = object({})
function kismet:BoxTraceMultiForObjects(world, from, to, half, rot, types, complex, ignore, draw, hits)
    traceCalls[#traceCalls + 1] = { from = from, half = half, yaw = rot.Yaw, ignore = ignore }
    for _, h in ipairs(traceHits) do
        if not h.atX or math.abs(from.X - h.atX) < 300 then hits[#hits + 1] = h end -- a hit belongs to the portal it was put in
    end
    return #hits > 0
end
-- the ground: there everywhere, unless a test takes it away
local groundLoaded, groundActor = true, object({ GetClass = function() return object({ GetFName = function() return { ToString = function() return 'Landscape' end } end }) end })
function kismet:LineTraceSingle(_, from, to, _, _, _, _, hit)
    if not groundLoaded or from.Z < 0 or to.Z > 0 then return false end
    hit.ImpactPoint = { X = from.X, Y = from.Y, Z = 0 }
    hit.HitObjectHandle = { Actor = { Get = function() return groundActor end } }
    return true
end
objects['/Script/Engine.Default__KismetSystemLibrary'] = kismet
objects['/Script/Engine.Pawn'] = PAWN
objects['/Script/Engine.StaticMeshActor'] = shieldClass
function StaticFindObject(path)
    if classes[path] then return classes[path] end
    return objects[path] or object({ gone = true })
end
function LoadAsset(path) if path:find('SM_ComBarrier', 1, true) then return shieldMesh end return object({ gone = true }) end

-- a shield actor the fake world spawns
local spawned = {}
local function newShield(loc, rot)
    local n = #spawned + 1
    local mat = object({ GetClass = function() return object({ GetFName = function() return { ToString = function() return 'MaterialInstanceConstant' end } end }) end })
    local mid = object({ colours = {} })
    mid.GetClass = function() return object({ GetFName = function() return { ToString = function() return 'MaterialInstanceDynamic' end } end }) end
    mid.SetVectorParameterValue = function(self, name, v) self.colours[#self.colours + 1] = { name = name.text, v = v } end
    local comp = object({ currentMat = mat, mids = 0 })
    comp.SetMobility = function() end
    comp.SetForceDisableNanite = function() end
    comp.SetCastShadow = function() end
    comp.SetStaticMesh = function(self, m) self.mesh = m end
    comp.SetCollisionEnabled = function(self, v) self.collision = v end
    comp.GetMaterial = function(self) return self.currentMat end
    comp.CreateDynamicMaterialInstance = function(self, slot, parent) self.mids = self.mids + 1 self.currentMat = mid return mid end
    local a = object({ loc = loc, rot = rot, scale = { X = 1, Y = 1, Z = 1 }, hidden = false, destroyed = false, StaticMeshComponent = comp, mid = mid })
    a.K2_SetActorLocationAndRotation = function(self, l, r) self.loc, self.rot = l, r return true end
    a.SetActorScale3D = function(self, s) self.scale = s end
    a.SetActorHiddenInGame = function(self, h) self.hidden = h end
    a.K2_DestroyActor = function(self) self.destroyed = true self.gone = true end
    a.GetFullName = function() return 'StaticMeshActor /Temp/Shield_' .. n end
    objects['/Temp/Shield_' .. n] = a
    spawned[#spawned + 1] = a
    return a
end
local world = object({ SpawnActor = function(_, cls, loc, rot) return newShield(loc, rot) end })

-- pieces and consoles
local pieces, totems, consolesInWorld = {}, {}, {}
local function piece(row, x, y, z, yaw)
    local a = object({ m_BuildingType = { Name = text(row) }, pos = { X = x, Y = y, Z = z }, yaw = yaw or 0, bActorIsBeingDestroyed = false })
    a.GetFName = function() return { ToString = function() return 'BP_BasicTable_Placeable_C_' .. a.address end } end
    a.K2_GetActorLocation = function(self) return self.pos end
    a.K2_GetActorRotation = function(self) return { Yaw = self.yaw, Pitch = 0, Roll = 0 } end
    pieces[#pieces + 1] = a
    return a
end
local entity = 0x900
local function console(x, y, z, yaw, name, totem)
    entity = entity + 1
    local list = { n = 0 }
    function list:Empty() for i = 1, self.n do self[i] = nil end self.n = 0 end
    function list:GetArrayNum() return self.n end
    setmetatable(list, { __newindex = function(t, k, v) rawset(t, k, v) if type(k) == 'number' and k > t.n then t.n = k end end })
    local a = object({
        pos = { X = x, Y = y, Z = z }, yaw = yaw, on = true,
        m_BuildingType = { Name = text('WC_PortalConsole') },
        m_PlaceableDisplayCustomName = text(name or '##WC_PortalConsole'),
        m_InteractionsComponent = object({ m_InteractionList = list, m_InteractableDisplayName = text(''), m_MaxNumInteractionsWithoutWheel = 2 }),
        m_bIsHologram = false, bHidden = false, bActorIsBeingDestroyed = false,
        EntityId = { m_Id = entity }, m_TotemOwnerEntityId = { m_Id = totem or 77 },
    })
    a.K2_GetActorLocation = function(self) return self.pos end
    a.K2_GetActorRotation = function(self) return { Yaw = self.yaw, Pitch = 0, Roll = 0 } end
    a.IsPlaceableOn = function(self) return self.on end
    a.GetWorld = function() return world end
    consolesInWorld[#consolesInWorld + 1] = a
    return a
end
local function totem(id, produced, consumed)
    local t = object({ EntityId = { m_Id = id }, m_PowerCircuits = { { m_TotalPowerProduction = produced, m_TotalPowerConsumption = consumed } } })
    totems[#totems + 1] = t
    return t
end
local vehiclesInWorld = {}
local arrivalComps = {} -- the arrival points of this map (TravelDestinationComponents), when a test puts some
function FindAllOf(cls)
    if cls == 'TravelDestinationComponent' then return arrivalComps end
    if cls == 'DuneVehicle' then return vehiclesInWorld end
    if cls == 'BP_SpiceSiloContainer_C' then return consolesInWorld end
    if cls == 'BP_BasicTable_Placeable_C' then return pieces end
    if cls == 'DunePlaceableTotem' then return totems end
end
-- the player: a character on foot
local CHARACTER = object({})
objects['/Script/Engine.Character'] = CHARACTER
local seconds = 0
objects['/Script/Engine.Default__GameplayStatics'] = object({ GetRealTimeSeconds = function() return seconds end })
local refuse = 0 -- how many teleports to refuse before one is allowed
-- a place where something stands: the game pushes the traveller out of it by itself and says it moved (the tank under the Garage, 2026-12-24). `shove(at)` -> how far
-- down it is pushed there, or nil
local shove = function() end
local controlYaw = 10
local pawn = object({ pos = { X = 0, Y = 0, Z = 0 }, yaw = 10, moves = {} })
pawn.IsA = function(_, cls) return cls == CHARACTER end
pawn.K2_GetActorLocation = function(self) return self.pos end
pawn.K2_GetActorRotation = function(self) return { Pitch = 0, Yaw = self.yaw, Roll = 0 } end
pawn.K2_TeleportTo = function(self, at, rot)
    if refuse > 0 then refuse = refuse - 1 return false end
    self.pos, self.yaw = { X = at.X, Y = at.Y, Z = at.Z - (shove(at) or 0) }, rot.Yaw
    self.moves[#self.moves + 1] = { at = at, yaw = rot.Yaw }
    return true
end
local pc = object({})
local current = pawn
pc.K2_GetPawn = function() return current end
pc.GetControlRotation = function() return { Pitch = 0, Yaw = controlYaw, Roll = 0 } end
pc.SetControlRotation = function(_, r) controlYaw = r.Yaw end
function FindFirstOf(name) if name == 'PlayerController' then return pc end return object({ gone = true }) end
local loops = {}
function LoopInGameThreadWithDelay(ms, fn) loops[#loops + 1] = { ms = ms, fn = fn } return loops[#loops] end
function CancelDelayedAction(l) for i = #loops, 1, -1 do if loops[i] == l then table.remove(loops, i) end end end
function RegisterHook() return 1, 2 end
local loadMapHooks = {}
function RegisterLoadMapPreHook(fn) loadMapHooks[#loadMapHooks + 1] = fn end

local file = os.tmpname()
os.remove(file)
local C = dofile('Portals/Scripts/consoles.lua')
-- the fuel: Spice Residue by console (a hundred each unless a test says otherwise), and what the mod took
local W = dofile('Portals/Scripts/world.lua')
local fuelIn, fuelDefault, taken = {}, 100, {}
local mapsFile = os.tmpname() -- what this map publishes for the others (section 11)
os.remove(mapsFile)
local departs, departResult = {}, { true } -- the trips to another map the teleport watcher started (section 11)
local function fuelOf(actor) local v = fuelIn[actor] if v == nil then v = fuelDefault end return v end
W.fuelOf = function(p) return fuelOf(p.actor) end
local said = {}
C.start({ window = { start = function() return true end }, log = log, file = file, mapsFile = mapsFile, world = W, say = function(t) said[#said + 1] = t return true end,
    depart = function(c) departs[#departs + 1] = c return table.unpack(departResult) end, take = function(p, n)
    taken[#taken + 1] = { portal = p, n = n }
    fuelIn[p.actor] = fuelOf(p.actor) - n
    return n
end })
local function pass() loops[1].fn() end
local function head(a) return a.m_InteractionsComponent.m_InteractableDisplayName.text end

-- ---- 1. a console, no frame -----------------------------------------------------------------------------------------------
totem(77, 11900, 8101)
local a = console(256, 300, 0, 0, 'Alpha')
pass()
check(head(a) == 'Alpha\nNo portal frame' and #spawned == 0, 'a console with no pillars round it shows "No portal frame" and no shield')
check(logged('Alpha: no portal frame within reach (0 pillars and 0 arcs standing)'), 'and the log says what is standing')

-- ---- 2. a frame: two pillars a tile apart and an arc over the gap ---------------------------------------------------------
piece('WC_PortalPillar', 0, 0, 0) piece('WC_PortalPillar', 512, 0, 0)
local arcPiece = piece('WC_PortalArc', 256, 0, 384, 0)
pass()
check(#spawned == 1, 'a frame beside the console: one shield')
local s1 = spawned[1]
check(s1 and s1.scale.Z and near(s1.scale.Z, 272 / 516, 1e-4) and near(s1.scale.X, (391 + 12) / 766, 1e-4) and s1.scale.Y == 1,
    'the shield is stretched to the opening: 391 cm between the pillars (plus the tuck), 272 cm under the arc')
check(s1 and near(s1.loc.X, 256) and near(s1.loc.Y, 19.9) and near(s1.loc.Z, 8 * 272 / 516, 1e-3) and s1.rot.Yaw == 0,
    'on the frame\'s plane (the middle of its thickness), its bottom on the floor, turned to the gap')
check(s1 and s1.StaticMeshComponent.collision == 0 and s1.StaticMeshComponent.mesh == shieldMesh, 'a visual only: its collision is off')
local lastColour = s1 and s1.mid.colours[#s1.mid.colours]
check(lastColour and lastColour.name == 'Shield Color' and lastColour.v.r == 1.0 and near(lastColour.v.G, 0.03) and s1.hidden == false,
    'one console and nowhere to go: the shield is red (the table has the lowercase r)')
check(a.m_InteractionsComponent.m_InteractableDisplayName.text == 'Alpha\nNo other portal yet', 'the title says there is no other portal yet')
check(logged('Alpha: portal frame of 1 tile, 384 cm high, front toward 90 degrees (console at yaw 0); the opening is clear; power on; shield red'),
    'the log says the frame, the front (the console at yaw 0 points along +Y: 90 degrees) and the shield')

-- ---- 3. the front is the way the console points -------------------------------------------------------------------------
a.yaw = 180 -- turned round
pass()
check(logged('front toward -90 degrees (console at yaw 180)'), 'a console turned round makes the other side the front')
a.yaw = 0
pass()

-- ---- 4. a second portal and its console: both green ---------------------------------------------------------------------------
piece('WC_PortalPillar', 4000, 0, 0) piece('WC_PortalPillar', 4512, 0, 0) piece('WC_PortalArc', 4256, 0, 384, 0)
local b = console(4256, -300, 0, 0, 'Beta')
pass()
check(#spawned == 2 and spawned[1].mid.colours[#spawned[1].mid.colours].v.G == 1.0 and spawned[2].mid.colours[#spawned[2].mid.colours].v.G == 1.0,
    'two portals, both powered: both shields green')
check(head(a) == 'Alpha\nTo: Beta' and head(b) == 'Beta\nTo: Alpha', 'each console shows the other as its destination')
local paints = #spawned[1].mid.colours
pass() pass()
check(#spawned[1].mid.colours == paints and #spawned == 2, 'nothing is repainted or respawned while nothing changes')

-- ---- 4b. the fuel -----------------------------------------------------------------------------------------------------------------
fuelIn[a], fuelIn[b] = 0, 0
pass()
check(spawned[1].mid.colours[#spawned[1].mid.colours].v.G == 0.03 and head(a) == 'Alpha\nTo: Beta (needs 10 Spice Residue, 0 in the network)',
    'no Spice Residue anywhere: the shield is red and the title says what is needed')
check(logged('Alpha: 0 Spice Residue in its storage') and logged('shield red (fuel)'), 'the log says the fuel and the reason')
fuelIn[b] = 10
pass()
check(spawned[1].mid.colours[#spawned[1].mid.colours].v.G == 1.0 and head(a) == 'Alpha\nTo: Beta', 'the other console holds the 10: it fuels the whole network, green')
do -- the helper of the Storage Sorter is not there: the reason is on the title and in the log
    local read = W.fuelOf
    W.fuelOf = function() return nil, "WiseCore's native helper (version 4) is not loaded (update WiseCore)" end
    fuelIn[a], fuelIn[b] = 0, 0
    pass()
    check(head(a) == "Alpha\nTo: Beta (WiseCore's native helper (version 4) is not loaded (update WiseCore))" and spawned[1].mid.colours[#spawned[1].mid.colours].v.G == 0.03,
        'the fuel cannot be read: red, and the title says why')
    check(logged("Alpha: its Spice Residue cannot be read (WiseCore's native helper (version 4) is not loaded (update WiseCore))"), 'and so does the log')
    W.fuelOf = read
end
fuelIn[a], fuelIn[b] = nil, nil
pass()

-- ---- 5. something in the opening ------------------------------------------------------------------------------------------------
local wallPart = object({ GetCollisionResponseToChannel = function() return 2 end })
local wall = object({ IsA = function() return false end, GetClass = function() return object({ GetFName = function() return { ToString = function() return 'BP_Wall_C' end } end }) end })
local function hit(actor, part) return { Component = { Get = function() return part end }, HitObjectHandle = { Actor = { Get = function() return actor end } } } end
traceHits = { hit(wall, wallPart) }
traceHits[1].atX = 256
pass()
check(head(a) == 'Alpha\nSomething stands in the portal' and spawned[1].hidden == true, 'a wall put in the opening: the portal shuts and the shield goes')
check(logged('something stands in the opening (BP_Wall_C)'), 'the log names it')
check(head(b) == 'Beta\nTo: Alpha (not working)' and spawned[2].mid.colours[#spawned[2].mid.colours].v.G == 0.03, 'the other portal still goes to Alpha, which is shut: it turns red, the title says so')
local call
for _, c in ipairs(traceCalls) do if near(c.from.X, 256) then call = c end end
check(call and near(call.from.X, 256) and near(call.from.Z, 10 + (272 - 20) / 2, 1e-3) and near(call.half.X, 195.5 - 10) and near(call.half.Z, (272 - 20) / 2, 1e-3) and call.yaw == 0,
    'the box sweep is the opening, inset from the pillars, the arc and the floor')
traceHits = { hit(object({ IsA = function(_, cls) return cls == PAWN end }), wallPart) }
pass()
check(head(a) == 'Alpha\nTo: Beta', 'a pawn (the traveller) in the opening does not count')
traceHits = { hit(pieces[1], wallPart) }
pass()
check(head(a) == 'Alpha\nTo: Beta', 'nor does the frame\'s own pillar')
traceHits = { hit(wall, object({ GetCollisionResponseToChannel = function() return 0 end })) }
pass()
check(head(a) == 'Alpha\nTo: Beta', 'nor a part the pawn walks through')
traceHits = {}
pass()
check(spawned[1].hidden == false, 'the opening is clear again: the shield is back')

-- ---- 6. power -----------------------------------------------------------------------------------------------------------------
a.on = false
pass()
check(spawned[1].hidden == true and head(a) == 'Alpha\nTo: Beta', 'a console switched off: its shield is off')
check(spawned[2].mid.colours[#spawned[2].mid.colours].v.G == 0.03, 'and the other portal\'s destination has no power: red')
a.on = true
totems[1].m_PowerCircuits = { { m_TotalPowerProduction = 100, m_TotalPowerConsumption = 700 } }
pass()
check(spawned[1].hidden == true and spawned[2].hidden == true, 'the base has too little power: both shields are off')
totems[1].m_PowerCircuits = { { m_TotalPowerProduction = 11900, m_TotalPowerConsumption = 8101 } }
pass()
check(spawned[1].hidden == false and spawned[2].hidden == false and spawned[1].mid.colours[#spawned[1].mid.colours].v.G == 1.0, 'power back: green again')

-- ---- 7. the arc taken away: the frame is gone -----------------------------------------------------------------------------------
table.remove(pieces, 3) -- the first portal's arc
pass()
check(head(a) == 'Alpha\nNo portal frame' and spawned[1].hidden == true, 'an arc dismantled: no frame, the shield goes')
pieces[#pieces + 1] = arcPiece
pass()
check(head(a) == 'Alpha\nTo: Beta' and spawned[1].hidden == false, 'put back: the portal works again')

-- ---- 8. a console gone, a world change ---------------------------------------------------------------------------------------------
table.remove(consolesInWorld, 2) -- Beta is dismantled
pass()
check(spawned[2].destroyed == true, 'a dismantled console\'s shield is taken away')
loadMapHooks[1]()
local before = #spawned
pass()
check(#spawned == before + 1, 'after a world change the shields are made again, not looked up')

-- ---- 9. two portals that share a pillar ---------------------------------------------------------------------------------------
for i = #pieces, 1, -1 do pieces[i] = nil end
for i = #consolesInWorld, 1, -1 do consolesInWorld[i] = nil end
piece('WC_PortalPillar', 8000, 0, 0) piece('WC_PortalPillar', 8512, 0, 0) piece('WC_PortalPillar', 9024, 0, 0)
piece('WC_PortalArc', 8256, 0, 384, 0) piece('WC_PortalArc', 8768, 0, 384, 0)
local left, right = console(8256, 300, 0, 0, 'Left'), console(8768, 300, 0, 0, 'Right')
local first = #spawned
pass()
local live = {}
for i = first + 1, #spawned do if not spawned[i].destroyed then live[#live + 1] = spawned[i] end end
table.sort(live, function(p, q) return p.loc.X < q.loc.X end)
check(#live == 2 and near(live[1].loc.X, 8256) and near(live[2].loc.X, 8768) and near(live[1].scale.X, 403 / 766, 1e-3) and near(live[2].scale.X, 403 / 766, 1e-3),
    'three pillars in a row with two consoles: two shields, one tile wide each, none across the middle pillar')
check(head(left) == 'Left\nTo: Right' and head(right) == 'Right\nTo: Left', 'and the two portals go to each other')

-- ---- 10. walking through a portal -----------------------------------------------------------------------------------------------
local function walk(x, y, z, dt)
    seconds = seconds + (dt or 0.05)
    pawn.pos = { X = x, Y = y, Z = z }
    loops[2].fn()
end
walk(8256, -80, 90) -- Left's plane is y = 0 (its front is +Y): a step through it from behind
walk(8256, 40, 90)
check(#pawn.moves == 1, 'walking through a green portal moves the player once')
local mv = pawn.moves[1]
check(mv and near(mv.at.X, 8768) and near(mv.at.Y, 130) and near(mv.at.Z, 90), 'to the front of the other portal (its console points +Y), 130 cm out, at the same height')
check(near(pawn.yaw, 10) and controlYaw == 10, 'both frames face the same way: not turned')
check(logged('Left -> Right: crossed') and logged('came out 8768, 130, 90 on the front'), 'the log says it')
-- the arrival is at the destination's plane side: walking on does nothing; walking back into Right takes the player to Left
walk(8768, 160, 90, 1) walk(8768, 160, 90, 1)
check(#pawn.moves == 1, 'standing near the arrival does not send the player back')
walk(8768, 300, 90, 1)
walk(8768, 60, 90) -- into Right from its front side
walk(8768, -20, 90)
check(#pawn.moves == 2 and near(pawn.moves[2].at.X, 8256) and near(pawn.moves[2].at.Y, 130) and near(pawn.yaw, 10 + 180), 'from the front of Right it comes out on the front of Left, turned round to walk away')
-- a refused spot: the next one further out is tried
walk(8256, 300, 90, 2)
refuse = 1
walk(8256, 60, 90) walk(8256, -20, 90)
check(#pawn.moves == 3 and near(pawn.moves[3].at.Y, 130 + 60) and logged('the exact spot was refused: a spot further out'), 'a refused arrival spot: the next one 60 cm further out')
-- the fuel of those trips: 10 Spice Residue each, from the console the traveller left
check(#taken == 3 and taken[1].n == 10 and taken[1].portal.actor == left and taken[2].portal.actor == right and taken[3].portal.actor == left,
    'every trip takes 10 Spice Residue, from the console it started at')
check(logged('10 Spice Residue for the trip: 10 from Left'), 'the log says it')
-- not enough in the departure console: the rest comes from the others
fuelIn[left], fuelIn[right] = 4, 100
pass()
walk(8256, 300, 90, 2) walk(8256, 60, 90) walk(8256, -20, 90)
check(#pawn.moves == 4 and #taken == 5 and taken[4].portal.actor == left and taken[4].n == 4 and taken[5].portal.actor == right and taken[5].n == 6,
    'Left holds 4: its 4 first, then 6 from Right')
-- the count at the crossing is fresh: the shield is up to a second old
fuelIn[left], fuelIn[right] = 100, 100
pass()
fuelIn[left], fuelIn[right] = 2, 3
walk(8256, 300, 90, 2) walk(8256, 60, 90) walk(8256, -20, 90)
check(#pawn.moves == 4 and #taken == 5, 'the Spice Residue was taken out meanwhile: nobody is moved and nothing is taken')
check(logged('Left: not enough Spice Residue (10 needed, 5 in the network), nobody moved'), 'the log says why')
check(#said == 1, 'and the player is told')
fuelIn[left], fuelIn[right] = 100, 100
pass()
-- walking into a red shield says why
for k in pairs(said) do said[k] = nil end
fuelIn[left], fuelIn[right] = 3, 2
pass()
local movesBefore = #pawn.moves
walk(8256, 300, 90, 2) walk(8256, 60, 90) walk(8256, -20, 90)
check(#pawn.moves == movesBefore and #said == 1 and said[1] == 'Left: not enough Spice Residue (10 needed, 5 in the network)',
    'walking into a red shield: nobody moves and the player is told why')
check(logged('walked into a red shield: Left: not enough Spice Residue'), 'and the log has it')
walk(8256, 60, 90, 0.5) walk(8256, -20, 90, 0.5)
check(#said == 1, 'it does not say it again within a few seconds')
fuelIn[left], fuelIn[right] = 100, 100
pass()
-- no room anywhere costs nothing
refuse = math.huge
walk(8256, 300, 90, 2) walk(8256, 60, 90) walk(8256, -20, 90)
check(#pawn.moves == 4 and #taken == 5 and logged('Right: the way out is blocked and there is no free place within 60 m: you stay at Left') and said[#said]:find('no free place', 1, true),
    'when there is no free place anywhere the fuel stays, and he is told')
refuse = 0
-- a wall in the exit, and the game does not refuse: it pushes the player out of it, under the floor, and says he moved
do
    local nT, yaw = #taken, pawn.yaw
    local function paid() local n = 0 for i = nT + 1, #taken do n = n + taken[i].n end return n end
    shove = function(at) return at.Y ~= -20 and 835 or nil end
    walk(8256, 300, 90, 2) walk(8256, 60, 90) walk(8256, -20, 90)
    check(near(pawn.pos.X, 8256) and near(pawn.pos.Y, -20) and near(pawn.pos.Z, 90) and pawn.yaw == yaw and paid() == 0,
        'pushed under the floor at every spot: the player is back where he crossed, turned as he was, and pays nothing')
    shove = function(at) return at.Y > 0 and at.Y < 150 and 835 or nil end
    walk(7856, -20, 90, 2) walk(7856, 300, 90) -- round the frame, not back through it
    walk(8256, 300, 90, 2) walk(8256, 60, 90) walk(8256, -20, 90)
    check(near(pawn.pos.Y, 130 + 60) and near(pawn.pos.Z, 90) and paid() == 10, 'pushed under the floor at the exact spot only: he comes out at the next one, on the floor')
    shove = function(at) return at.Y > 0 and 30 or nil end
    walk(8256, 300, 90, 2) walk(8256, 60, 90) walk(8256, -20, 90)
    check(near(pawn.pos.Y, 130) and near(pawn.pos.Z, 60), 'pushed aside by a hand: that is where he comes out')
    -- walls in front of the portal: he comes out at the nearest free place, on the floor
    nT = #taken
    shove = function(at) return at.Y > 0 and at.Y < 900 and math.abs(at.X - 8768) < 900 and 835 or nil end
    walk(8256, 300, 90, 2) walk(8256, 60, 90) walk(8256, -20, 90)
    local away = math.sqrt((pawn.pos.X - 8768) ^ 2 + pawn.pos.Y ^ 2)
    check(near(pawn.pos.Z, 130) and away > 100 and away < 1600 and paid() == 10 and said[#said]:find('Right: the way out is blocked: you are', 1, true)
        and said[#said]:find('m from the portal, on the same floor', 1, true), 'on foot, everything in front is taken: a free place near it, on the floor, and he is told')
    shove = function() end
    walk(7856, -20, 90, 2) walk(7856, 300, 90)
    walk(8256, 300, 90, 2)
end
walk(8256, 300, 90, 2)
fuelIn[left], fuelIn[right] = nil, nil
-- a red shield takes nobody
spawned[#spawned].hidden = spawned[#spawned].hidden
totems[1].m_PowerCircuits = { { m_TotalPowerProduction = 1, m_TotalPowerConsumption = 700 } }
pass()
local count = #pawn.moves
walk(8256, 300, 90, 2) walk(8256, 60, 90) walk(8256, -20, 90)
check(#pawn.moves == count, 'with the base out of power the shield is off and nobody is moved')
totems[1].m_PowerCircuits = { { m_TotalPowerProduction = 11900, m_TotalPowerConsumption = 8101 } }
pass()

-- ---- 11. driving through a portal -----------------------------------------------------------------------------------------------
local VEHICLE = object({})
objects['/Script/DuneSandbox.DuneVehicle'] = VEHICLE
local function classOf(names)
    local function at(i)
        if not names[i] then return object({ gone = true }) end
        local c = object({})
        c.GetFName = function() return { ToString = function() return names[i] end } end
        c.GetSuperStruct = function() return at(i + 1) end
        return c
    end
    return at(1)
end
-- a vehicle: the middle of its body (center), its pivot 20 cm ahead and 50 under that middle, half-size 150 by 60, a driver in it
local refuseBox = false -- when set, a container's teleport is refused
local function vehicleOf(names, x, y, z, flier)
    local v = object({ center = { x = x, y = y, z = z }, offset = { x = 20, y = 0, z = -50 }, yaw = 10, moves = {}, vel = { X = 0, Y = 0, Z = 0 }, pushes = {}, extent = { X = 150, Y = 60, Z = 50 } })
    v.driver = object({ collision = true, during = {} })
    v.driver.GetActorEnableCollision = function(self) return self.collision end
    v.driver.SetActorEnableCollision = function(self, on) self.collision = on end
    v.IsA = function(_, cls) return cls == VEHICLE end
    v.GetClass = function() return classOf(names) end
    v.GetFName = function() return { ToString = function() return names[1] .. '_1' end } end
    v.K2_GetActorLocation = function(self) return { X = self.center.x + self.offset.x, Y = self.center.y + self.offset.y, Z = self.center.z + self.offset.z } end
    v.K2_GetActorRotation = function(self) return { Pitch = 1, Yaw = self.yaw, Roll = 2 } end
    v.GetActorBounds = function(self, onlyColliding, origin, extent)
        origin.X, origin.Y, origin.Z = self.center.x, self.center.y, self.center.z
        extent.X, extent.Y, extent.Z = self.extent.X, self.extent.Y, self.extent.Z
    end
    v.GetSeatedCharacters = function(self) return { self.driver } end
    v.K2_TeleportTo = function(self, at, rot)
        self.driver.during[#self.driver.during + 1] = self.driver.collision
        if refuse > 0 then refuse = refuse - 1 return false end
        if refuseBox and names[1] == 'BP_ContainerVehicle_C' then return false end
        self.center = { x = at.X - self.offset.x, y = at.Y - self.offset.y, z = at.Z - self.offset.z - (shove(at) or 0) }
        self.yaw = rot.Yaw
        self.moves[#self.moves + 1] = { at = at, rot = rot }
        return true
    end
    v.GetVelocity = function(self) return self.vel end
    v.AddImpulse = function(self, impulse, a, b)
        self.vel = { X = self.vel.X + impulse.X / 20, Y = self.vel.Y + impulse.Y / 20, Z = self.vel.Z + impulse.Z / 20 }
        self.pushes[#self.pushes + 1] = impulse
    end
    if flier then -- a flying vehicle keeps its own control rotator
        v.ctl = { Pitch = 3, Yaw = 40, Roll = 0 }
        v.GetControlRotator = function(self) return self.ctl end
        v.SetControlRotator = function(self, r) self.ctl = { Pitch = r.Pitch, Yaw = r.Yaw, Roll = r.Roll } end
    end
    v.pivotAfter = function(self, cx, cy, cz, turn) -- where the pivot goes for a middle at cx, cy, cz and a vehicle turned by `turn` degrees
        local a = math.rad(turn)
        return cx + self.offset.x * math.cos(a) - self.offset.y * math.sin(a), cy + self.offset.x * math.sin(a) + self.offset.y * math.cos(a), cz + self.offset.z
    end
    vehiclesInWorld[#vehiclesInWorld + 1] = v
    return v
end
local function follow(v) -- what hangs from a vehicle hangs there again wherever the test puts it
    for _, f in ipairs(v.followers or {}) do f.actor.center = { x = v.center.x + f.dx, y = v.center.y + f.dy, z = v.center.z + f.dz } end
end
local function drive(v, x, y, z, dt)
    seconds = seconds + (dt or 0.05)
    v.center = { x = x, y = y, z = z }
    follow(v)
    loops[2].fn()
end
-- sets a vehicle down somewhere without it driving there: the player's pawn is something else for a poll, so the next poll starts a new track
local nothing = object({ IsA = function() return false end })
local function place(v, x, y)
    seconds = seconds + 2
    current = nothing
    loops[2].fn()
    v.center = { x = x, y = y, z = 100 }
    follow(v)
    current = v
    loops[2].fn()
end
local function through(v, x, from, to) -- from y = `from` through the plane (y = 0) to y = `to`, the middle of the body at 100 cm
    place(v, x, from)
    drive(v, x, from < 0 and -80 or 80, 100) drive(v, x, to, 100)
end

-- mounting and dismounting is no walk through a gate: the step from the character to the vehicle's middle is not a crossing
local bike = vehicleOf({ 'BP_Sandbike_CHOAM_C', 'BP_SandbikeBase_C', 'DuneSandbikeVehicle', 'DuneVehicle' }, 8256, 40, 100)
current = pawn
walk(8256, -40, 90, 2)
local moved = #pawn.moves
current = bike
loops[2].fn() loops[2].fn()
check(#pawn.moves == moved and #bike.moves == 0, 'mounting a bike whose middle is across the plane from where the player stood: nobody moves')
check(logged('driving BP_Sandbike_CHOAM_C: a portal takes it as a bike (15 Spice Residue)'), 'the log says what is being driven and its price')
check(logged('its body: bounds, half-size 150 cm'), 'and how its size was read')
current = pawn
loops[2].fn()

-- a bike through Left's plane from behind comes out on Right's front, its body's middle 210 cm out (150 + the margin)
local nTaken = #taken
through(bike, 8256, -300, 40)
local bx, by, bz = bike:pivotAfter(8768, 210, 100 + 15, 0)
check(#bike.moves == 1 and near(bike.moves[1].at.X, bx) and near(bike.moves[1].at.Y, by) and near(bike.moves[1].at.Z, bz),
    'the bike comes out on the front of the other portal, its middle 210 cm from the plane and 15 cm higher, its pivot where its offset puts it')
check(near(bike.center.x, 8768) and near(bike.center.y, 210) and near(bike.center.z, 115), 'so the middle of its body is at the arrival')
check(bike.moves[1].rot.Pitch == 1 and bike.moves[1].rot.Roll == 2 and near(bike.moves[1].rot.Yaw, 10), 'it keeps its pitch and roll, and the two frames face the same way: not turned')
check(bike.driver.during[1] == false and bike.driver.collision == true, 'the driver\'s collision was off for the move and is back on')
check(#taken == nTaken + 1 and taken[#taken].n == 15 and taken[#taken].portal.actor == left, 'a bike pays 15 Spice Residue, from the console it left')
check(logged('15 Spice Residue for the trip: 15 from Left') and logged('BP_Sandbike_CHOAM_C as a bike'), 'the log says it')

-- the speed turns with the vehicle: from the front of Right to the front of Left is a half turn
bike.vel = { X = 0, Y = -2000, Z = 0 }
local nBike = #bike.moves
place(bike, 8768, 600)
drive(bike, 8768, 80, 100) drive(bike, 8768, -40, 100)
check(#bike.moves == nBike + 1 and near(bike.yaw, 10 + 180), 'from the front of Right it comes out turned round')
check(bike.vel.Y == -2000, 'at the move the game keeps the speed as it was (the fake does)')
loops[2].fn()
seconds = seconds + 0.1
loops[2].fn()
check(near(bike.vel.Y, 2000) and near(bike.vel.X, 0), 'a tenth of a second later the speed is turned with the bike: it goes on the way it faces')
check(#bike.pushes == 1 and logged('speed before the move 0, -2000, 0; 0.1 s after 0, -2000, 0; wanted (turned) 0, 2000, 0; pushed by 0, 4000, 0'), 'one push, and the log says before, after and wanted')

-- a bike that is not fast has no speed to turn
bike.vel = { X = 0, Y = 0, Z = 0 }
place(bike, 8256, 600) drive(bike, 8256, 80, 100) drive(bike, 8256, -40, 100)
loops[2].fn() seconds = seconds + 0.1 loops[2].fn()
check(#bike.pushes == 1, 'a bike that stands still is not pushed')

-- a bike that goes through facing the same way is not pushed, even when gravity has it falling after the lift
bike.vel = { X = 0, Y = 2000, Z = 0 }
local nPush = #bike.pushes
through(bike, 8256, -300, 40)
bike.vel.Z = -150
loops[2].fn() seconds = seconds + 0.1 loops[2].fn()
check(#bike.pushes == nPush and bike.vel.Z == -150, 'a trip with no turn and a fall of 150 cm/s after the lift: no push, the fall is left alone')
bike.vel = { X = 0, Y = 0, Z = 0 }

-- the terrain at the other side is not loaded: the bike is held where it came out, then goes on at its speed, turned
do
    for k in pairs(said) do said[k] = nil end
    seconds = seconds + 5
    local nLoops = #loops
    loops[nLoops].fn() -- the watch over the trip before ends (hold.lua)
    check(#loops == nLoops - 1, 'the watch over the trip before is over')
    nLoops = #loops
    groundLoaded = false
    bike.vel = { X = 0, Y = -2000, Z = 0 }
    nPush = #bike.pushes
    place(bike, 8768, 600)
    drive(bike, 8768, 80, 100) drive(bike, 8768, -40, 100)
    check(#loops == nLoops + 1 and logged('Left: the ground is not loaded yet'), 'no ground on the other side: the bike is held')
    local cx, cy, cz, n = bike.center.x, bike.center.y, bike.center.z, #taken
    bike.vel = { X = 0, Y = 0, Z = 0 } -- the game takes the speed away at each move
    for _ = 1, 40 do
        seconds = seconds + 0.05
        bike.center.z = bike.center.z - 2 -- it falls between two frames
        loops[2].fn() loops[#loops].fn()
    end
    check(near(bike.center.x, cx) and near(bike.center.y, cy) and near(bike.center.z, cz) and #bike.pushes == nPush, 'two seconds later it is still there, and was not pushed')
    check(#taken == n and #said == 1 and said[1] == 'Left: waiting for the ground to load', 'nothing more is taken, and the player is told what it waits for')
    groundLoaded = true
    for _ = 1, 16 do seconds = seconds + 0.05 loops[#loops].fn() end -- 0.3 s of ground at looks 0.1 s apart, with room for rounding
    check(logged('Left: the ground is there, let go after'), 'the ground is there: let go')
    loops[2].fn() loops[2].fn()
    check(#bike.pushes == nPush, 'not pushed at once')
    seconds = seconds + 0.1 loops[2].fn()
    check(#bike.pushes == nPush + 1 and near(bike.vel.Y, 2000), 'a tenth of a second later it goes on with the speed it came with, turned')
    bike.vel = { X = 0, Y = 0, Z = 0 }
    fuelIn[left], fuelIn[right] = nil, nil
    pass()
end

-- a push waiting while the shields go off is dropped, not applied minutes later
bike.vel = { X = 0, Y = -2000, Z = 0 }
place(bike, 8768, 600)
drive(bike, 8768, 80, 100) drive(bike, 8768, -40, 100)
nPush = #bike.pushes
totems[1].m_PowerCircuits = { { m_TotalPowerProduction = 1, m_TotalPowerConsumption = 700 } }
pass()
loops[2].fn() -- no portal is live: the poll drops the push
totems[1].m_PowerCircuits = { { m_TotalPowerProduction = 11900, m_TotalPowerConsumption = 8101 } }
pass()
seconds = seconds + 30
loops[2].fn() loops[2].fn()
check(#bike.pushes == nPush, 'a push waiting when the portals go off is dropped')
bike.vel = { X = 0, Y = 0, Z = 0 }

-- not enough Spice Residue for a bike (15) while a player on foot (10) would do: it crosses, nobody moves, the player is told
for k in pairs(said) do said[k] = nil end
fuelIn[left], fuelIn[right] = 7, 5
pass()
local nMoves, nT = #bike.moves, #taken
through(bike, 8256, -300, 40)
check(#bike.moves == nMoves and #taken == nT and said[1] == 'Left: not enough Spice Residue (15 needed, 12 in the network)', 'twelve Spice Residue in the network: a bike is refused with its own price')
fuelIn[left], fuelIn[right] = 0, 0
pass()
for k in pairs(said) do said[k] = nil end
place(bike, 8256, 600) drive(bike, 8256, 80, 100) drive(bike, 8256, -40, 100)
check(#said == 1 and said[1] == 'Left: not enough Spice Residue (15 needed, 0 in the network)' and logged('drove into a red shield: Left: not enough Spice Residue (15 needed'),
    'driving into a red shield says why, with the bike\'s price')
fuelIn[left], fuelIn[right] = nil, nil
pass()

-- a blocked arrival costs nothing and the driver is put back
nMoves, nT = #bike.moves, #taken
refuse = math.huge
through(bike, 8256, -300, 40)
check(#bike.moves == nMoves and #taken == nT and logged('the way out is blocked') and bike.driver.collision == true, 'every spot and every place near it refused: the bike stays, no fuel taken, the driver\'s collision is on')
refuse = 0
-- walls built in the exit: the game pushes the vehicle out of them, 8 m down, and says it moved (the user's tank at the Garage, 2026-12-24)
shove = function(at) return math.abs(at.Y - 40) > 60 and 835 or nil end
through(bike, 8256, -300, 40)
check(near(bike.center.x, 8256) and near(bike.center.y, 40) and near(bike.center.z, 100) and #taken == nT and bike.driver.collision == true,
    'the game pushes the bike under the floor at every spot: it is back where it crossed, no fuel taken')
shove = function(at) return at.Y > 100 and at.Y < 240 and 835 or nil end
through(bike, 8256, -300, 40)
check(near(bike.center.y, 210 + 60) and near(bike.center.z, 115) and #taken == nT + 1, 'only at the exact spot: it comes out at the next one, on the floor')
shove = function() end

-- walls in front of the portal, and the vehicle does not fit there (the user, 2026-12-24: it must find a free, safe place near it, not underground)
do
    local function walls(at) return at.Y > 0 and at.Y < 900 and math.abs(at.X - 8768) < 900 end
    local function away() return math.sqrt((bike.center.x - 8768) ^ 2 + bike.center.y ^ 2) end
    local function run(s) -- the hold's frames, and the watcher's looks
        for _ = 1, math.floor(s / 0.05 + 0.5) do
            seconds = seconds + 0.05
            if #loops > 2 then loops[#loops].fn() end
            loops[2].fn()
        end
    end
    run(4)
    -- the ground there is loaded: at once
    shove = function(at) return walls(at) and 835 or nil end
    bike.vel = { X = 0, Y = 2000, Z = 0 }
    nT, nPush = #taken, #bike.pushes
    through(bike, 8256, -300, 40)
    check(near(bike.center.z, 30 + 50 + 15) and away() > 210 and away() < 2000 and not walls({ X = bike.center.x, Y = bike.center.y }), 'the bike is put on the nearest free place, on the floor')
    check(#taken == nT + 1 and taken[#taken].n == 15 and bike.driver.collision == true and said[#said]:find('Right: the way out is blocked: you are', 1, true), 'its driver pays, and is told how far the portal is')
    bike.vel = { X = 0, Y = 0, Z = 0 } -- the game takes the speed away at a move
    run(0.3)
    check(#bike.pushes == nPush, 'it stands still there: its speed is not given back')
    run(4)

    -- the terrain there is not loaded: it waits in the air over the front, then goes to a free place
    bike.vel = { X = 0, Y = 0, Z = 0 }
    nT = #taken
    groundLoaded = false
    through(bike, 8256, -300, 40)
    check(near(bike.center.z, 1500 + 15) and near(bike.center.x, 8768) and near(bike.center.y, 2500) and #taken == nT, 'far away: it waits 15 m over the front of the portal, nothing is paid yet')
    run(3)
    check(near(bike.center.z, 1500 + 15) and #taken == nT, 'and stays there while the ground is not loaded')
    groundLoaded = true
    run(0.6)
    check(near(bike.center.z, 95) and away() < 2000 and #taken == nT + 1 and logged('held 15 m over the front of the portal'), 'the ground is there: it is put on the nearest free place, and pays')
    run(4)

    -- the same with no free place at all: back to where it crossed
    local yaw = bike.yaw
    nT = #taken
    groundLoaded = false
    shove = function(at) return at.Z < 1000 and math.abs(at.Y - 40) > 60 and 835 or nil end
    through(bike, 8256, -300, 40)
    check(near(bike.center.z, 1500 + 15), 'it waits over the portal again')
    groundLoaded = true
    run(0.6)
    check(near(bike.center.x, 8256) and near(bike.center.y, 40) and near(bike.center.z, 115) and near((bike.yaw - yaw) % 360, 0) and #taken == nT and bike.driver.collision == true
        and said[#said]:find('no free place within 60 m: you stay at Left', 1, true), 'no free place: it is back where it crossed, turned as it was, nothing paid, its driver told')
    run(4)

    -- the vehicle is gone while it waits: forgotten
    groundLoaded = false
    shove = function(at) return walls(at) and 835 or nil end
    through(bike, 8256, -300, 40)
    bike.gone, groundLoaded = true, true
    current = nothing
    run(1)
    bike.gone = nil
    run(1)
    check(near(bike.center.z, 1500 + 15) and #taken == nT, 'the vehicle is gone while it waits: nothing more is done with it')
    shove = function() end
    place(bike, 8256, -300)
    run(4)
end

-- the Regis Tank goes through and pays its 35; in its turret seat the pawn is the turret, which is no vehicle of its own: nothing is followed
do
    local tank = vehicleOf({ 'BP_Tank_CHOAM_C', 'BP_TankBase_C', 'DuneTankVehicle', 'DuneVehicle' }, 8256, -300, 100)
    tank.extent = { X = 450, Y = 250, Z = 180 }
    nT = #taken
    through(tank, 8256, -900, 40)
    check(#tank.moves == 1 and near(tank.center.y, 450 + 60) and near(tank.center.x, 8768), 'the tank comes out on the other portal\'s front, as far as it is big')
    local paid = 0
    for i = nT + 1, #taken do paid = paid + taken[i].n end
    check(paid == 35 and logged('BP_Tank_CHOAM_C as a tank'), 'it pays 35 Spice Residue')
    place(tank, 8256, -900)
    drive(tank, 8256, -80, 100)
    nT = #taken
    current = nothing -- the player changes to the turret seat while the tank rolls on
    drive(tank, 8256, 40, 100)
    current = tank -- and back to the driver's seat on the other side
    loops[2].fn() loops[2].fn()
    check(#tank.moves == 1 and #taken == nT, 'rolling through with the player in the turret seat: it stays on this side and costs nothing')
    -- the game may lift it out of the floor, up to its own half-height (180); never push it down that far
    local function lifted(by)
        shove = function(at) return at.Y > 100 and at.Y < 520 and -by or nil end
        place(tank, 8256, -900)
        drive(tank, 8256, -80, 100) drive(tank, 8256, 40, 100)
        local y = tank.center.y
        shove = function() end
        place(tank, 8256, -900)
        return near(y, 450 + 60)
    end
    check(lifted(170) and not lifted(190) and not lifted(-170), 'lifted by less than its half-height it is there; lifted by more or pushed down it is not, and the next spot is taken')
    tank.center = { x = 1e6, y = 1e6, z = 0 }
    fuelIn[left], fuelIn[right] = nil, nil
    pass()
end

-- a Carrier brings what hangs from it, and pays for it
local carrier = vehicleOf({ 'BP_TransportOrnithopter_CHOAM_C', 'BP_OrnithopterBase_C', 'DuneOrnithopter', 'DuneVehicle' }, 8256, -300, 100)
carrier.extent = { X = 900, Y = 700, Z = 200 }
local box = vehicleOf({ 'BP_ContainerVehicle_C', 'DuneVehicle' }, 8256, -300, -100)
box.m_HarnessParent = carrier
local free = vehicleOf({ 'BP_Buggy_CHOAM_C', 'DuneVehicle' }, 100, 100, 0) -- another vehicle, standing about: not carried
free.m_HarnessParent = object({ gone = true })
nT = #taken
through(carrier, 8256, -1300, 40)
local c1 = carrier.moves[1]
local out = 900 + 60
check(#carrier.moves == 1 and near(carrier.center.y, out) and near(carrier.center.x, 8768), 'a Carrier comes out as far as it is big: 960 cm from the plane')
local total = 0
for i = nT + 1, #taken do total = total + taken[i].n end
check(total == 90, 'a Carrier with a container pays 50 + 40')
check(logged('90 Spice Residue for the trip') and logged('carrying BP_ContainerVehicle_C:'), 'the log says the load')

-- the load is teleported with the Carrier, where it hung: 300 cm ahead and 200 under it, the offset turned with the Carrier (a half turn here)
do
    box.m_HarnessParent = carrier
    box.followers = nil
    carrier.followers = { { actor = box, dx = 300, dy = 0, dz = -200 } }
    box.yaw = 30
    nT = #taken
    local nBox = #box.moves
    place(carrier, 8768, 1300)
    drive(carrier, 8768, 80, 100) drive(carrier, 8768, -40, 100)
    check(#box.moves == nBox + 1, 'the load is teleported when the Carrier is')
    local pivot = carrier:K2_GetActorLocation()
    local at = box:K2_GetActorLocation()
    check(near(at.X, pivot.X - 300) and near(at.Y, pivot.Y) and near(at.Z, pivot.Z - 200), 'to where it hung: the Carrier\'s new pivot plus the offset it had, turned a half round')
    check(near(box.yaw, 30 + 180) and box.moves[#box.moves].rot.Pitch == 1, 'turned with it, the pitch kept')
    check(logged('carrying BP_ContainerVehicle_C: teleported with it, to'), 'the log says so')
    loops[2].fn() seconds = seconds + 0.1 loops[2].fn()
    check(logged('carrying BP_ContainerVehicle_C 0.1 s after: 361 cm from the Carrier (361 cm before the move)'), 'and how far it hangs from the Carrier a tenth of a second later')
    seconds = seconds + 2 loops[2].fn()
    check(logged('the Carrier 2 s after the move: being harnessed') and logged('its cable component lists') and logged('carrying BP_ContainerVehicle_C 2 s after: being harnessed'), 'two seconds later the log says the harness state of the Carrier and of the load')
    -- a load that the game refuses to move is left to its cable, and the Carrier still goes
    fuelIn[left], fuelIn[right] = nil, nil -- 90 a trip: the network is filled again
    pass()
    refuseBox = true
    local nCar = #carrier.moves
    place(carrier, 8256, 1300)
    drive(carrier, 8256, 80, 100) drive(carrier, 8256, -40, 100)
    check(#carrier.moves == nCar + 1 and logged('carrying BP_ContainerVehicle_C: could not be teleported (refused)'), 'a load that is refused: the Carrier goes, the log says the cable pulls it')
    refuseBox = false
    -- walls in front of the portal and the ground not loaded: the load hangs under the Carrier in the air and at the free place, clear of the ground
    refuseBox = false
    local function hangs()
        return math.abs(math.sqrt((box.center.x - carrier.center.x) ^ 2 + (box.center.y - carrier.center.y) ^ 2) - 300) < 60 and near(box:K2_GetActorLocation().Z, carrier:K2_GetActorLocation().Z - 200)
    end
    local function run(s)
        for _ = 1, math.floor(s / 0.05 + 0.5) do seconds = seconds + 0.05 if #loops > 2 then loops[#loops].fn() end loops[2].fn() end
    end
    run(4)
    groundLoaded = false
    shove = function(at) return at.Z < 1000 and at.Y > 0 and at.Y < 2500 and math.abs(at.X - 8768) < 2500 and 835 or nil end
    place(carrier, 8256, 1300)
    drive(carrier, 8256, 80, 100) drive(carrier, 8256, -40, 100)
    check(near(carrier.center.z, 1500 + 15) and hangs(), 'a Carrier whose way out is blocked waits over the portal, its load under it')
    groundLoaded = true
    run(0.6)
    check(carrier.center.z < 1000 and hangs() and box:K2_GetActorLocation().Z >= 100 and logged('Right: the way out is blocked: you are'), 'and comes out at a free place with it, the load clear of the ground')
    shove = function() end
    run(4)
    carrier.followers = nil
    box.m_HarnessParent = nil
    fuelIn[left], fuelIn[right] = nil, nil
    pass()
end

-- a Carrier with a load that has no price takes nobody
local drone = vehicleOf({ 'BP_HunterSeeker_C', 'DuneVehicle' }, 8256, -300, -100)
drone.m_HarnessParent = carrier
box.m_HarnessParent = nil
nMoves, nT = #carrier.moves, #taken
through(carrier, 8256, -2000, 40)
check(#carrier.moves == nMoves and #taken == nT and logged('Left: BP_HunterSeeker_C cannot be carried through a portal, nobody moved'), 'a load with no price: the Carrier is not moved')
vehiclesInWorld[#vehiclesInWorld] = nil

-- a tall vehicle: its middle may be a little above the opening (its body reaches into it): the bike's half-height is 50, the opening 272 high
local nMoves2 = #bike.moves
place(bike, 8256, -300)
drive(bike, 8256, -80, 300) drive(bike, 8256, 40, 300)
check(#bike.moves == nMoves2 + 1 and near(bike.center.z, 272 + 15), 'a bike whose middle passes 28 cm above the opening (50 cm of leeway) is taken, and comes out at the top of the opening')
nMoves2 = #bike.moves
place(bike, 8256, -300)
drive(bike, 8256, -80, 400) drive(bike, 8256, 40, 400)
check(#bike.moves == nMoves2, 'a middle 128 cm above the opening is not taken')
check(logged('Left: the middle of the vehicle passed the plane') and logged('400 cm up (it is 272 high, and 50 cm of leeway for this vehicle): not taken; shield green'),
    'but the log says where it went through, so a miss can be understood')

-- a flying vehicle's own control rotator is turned with the view (probe 15): a half turn from the front of Right to the front of Left
local scout = vehicleOf({ 'BP_LightOrnithopter_Choam_C', 'BP_OrnithopterBase_C', 'DuneOrnithopter', 'DuneVehicle' }, 8768, 600, 100, true)
scout.vel = { X = 0, Y = -2000, Z = 0 }
local yawBefore = controlYaw
place(scout, 8768, 600)
drive(scout, 8768, 80, 100) drive(scout, 8768, -40, 100)
check(#scout.moves == 1 and near(controlYaw, yawBefore + 180), 'the player\'s view turns with the scout (a half turn)')
check(near(scout.ctl.Yaw, 40 + 180) and scout.ctl.Pitch == 3, 'and so does its own control rotator, the pitch kept')
check(bike.ctl == nil, 'a vehicle without one is not touched')
loops[2].fn() seconds = seconds + 0.1 loops[2].fn()
check(logged(string.format('view 0.1 s after the move: control rotation yaw %.0f, the vehicle\'s control rotator yaw 220, the vehicle\'s yaw 190', controlYaw)),
    'the log says the view a tenth of a second later')
vehiclesInWorld[#vehiclesInWorld] = nil

-- a vehicle the portals do not move (a drone's pilot, a harvester): nothing happens, said once
local harvester = vehicleOf({ 'BP_Harvester_C', 'DuneVehicle' }, 8256, -300, 100)
nMoves = #harvester.moves
through(harvester, 8256, -300, 40) through(harvester, 8256, -300, 40)
check(#harvester.moves == nMoves and logged('driving BP_Harvester_C: a portal does not move this kind of vehicle'), 'a vehicle with no kind is not moved, and the log says so')
local told = 0
for _, l in ipairs(logs) do if l:find('driving BP_Harvester_C', 1, true) then told = told + 1 end end
check(told == 1, 'once')

-- not in a vehicle and not a character: nothing
local other = object({ IsA = function() return false end, K2_GetActorLocation = function() return { X = 8256, Y = 40, Z = 90 } end })
local pm, bm = #pawn.moves, #bike.moves
current = other
loops[2].fn() loops[2].fn()
check(#pawn.moves == pm and #bike.moves == bm, 'a pawn that is neither a character nor a vehicle is left alone')
current = pawn

-- ---- 12. a big frame: 6 tiles wide, 3 pillars high (a Carrier Ornithopter's portal) ----------------------------------------------------
do
    local firstPiece = #pieces + 1
    for _, z in ipairs({ 0, 384, 768 }) do piece('WC_PortalPillar', 20000, 0, z) piece('WC_PortalPillar', 20000 + 3072, 0, z) end
    local low = {}
    for k = 0, 5 do low[#low + 1] = piece('WC_PortalArc', 20000 + 256 + 512 * k, 0, 1152, 0) end
    local big = console(20000 + 1536, 300, 0, 0, 'Zeta')
    pass()
    check(logged('Zeta: portal frame of 6 tiles, 1152 cm high'), 'a frame 6 tiles wide and 3 pillars high is a portal (it was limited to 4 tiles)')
    check(head(big):find('Zeta\nTo: ', 1, true) ~= nil, 'and its console shows where it goes')
    -- stacks of 7 pillars with the arcs on the 6th: one stack each (a column was cut at 4 pillars), so the frame is there
    for z = 1152, 1152 + 3 * 384, 384 do piece('WC_PortalPillar', 20000, 0, z) piece('WC_PortalPillar', 20000 + 3072, 0, z) end
    for k = 0, 5 do piece('WC_PortalArc', 20000 + 256 + 512 * k, 0, 6 * 384, 0) end
    for _, a in ipairs(low) do for i = #pieces, 1, -1 do if pieces[i] == a then table.remove(pieces, i) end end end
    pass()
    local zeta
    for _, q in ipairs(C.last) do if q.name == 'Zeta' then zeta = q end end
    check(zeta and zeta.frame and zeta.frame.tiles == 6 and zeta.frame.height == 2304, 'arcs on the 6th pillar of two 7-pillar stacks: a frame 2304 cm high')
    for i = #pieces, firstPiece, -1 do pieces[i] = nil end
    for i = #consolesInWorld, 1, -1 do if consolesInWorld[i] == big then table.remove(consolesInWorld, i) end end
    pass()
end

-- ---- 11. other maps ------------------------------------------------------------------------------------------------------------------
do
    local maps = dofile('Portals/Scripts/maps.lua')
    for i = #pieces, 1, -1 do pieces[i] = nil end
    for i = #consolesInWorld, 1, -1 do consolesInWorld[i] = nil end
    for i = #totems, 1, -1 do totems[i] = nil end
    totem(77, 11900, 8101)
    for _, x in ipairs({ 40000, 44000 }) do
        piece('WC_PortalPillar', x, 0, 0) piece('WC_PortalPillar', x + 512, 0, 0) piece('WC_PortalArc', x + 256, 0, 384, 0)
    end
    local zulu, yankee = console(40256, 300, 0, 0, 'Zulu'), console(44256, 300, 0, 0, 'Yankee')
    fuelIn[zulu], fuelIn[yankee] = 100, 100
    -- the world the player is in, by its name, and its arrival points
    pc.GetWorld = function() return world end
    world.GetFullName = function() return 'World /Game/Dune/Maps/Arrakis/SOC_1/Survival_1.Survival_1' end
    local function arrival(name, x, y, z)
        local owner = object({ K2_GetActorLocation = function() return { X = x, Y = y, Z = z } end })
        return object({ m_TravelDestinationName = text(name), GetOwner = function() return owner end })
    end
    arrivalComps[1], arrivalComps[2] = arrival('Overland_to_Survival1_E1', 1000, 2000, 3000), arrival('Overland_to_Survival1_N1', -5000, 90000, 3500)
    local realTime = os.time
    local clock = realTime() + 100 -- past the quiet time the world change of an earlier section started
    os.time = function() return clock end
    local function published() local f = io.open(mapsFile) if not f then return nil end local t = f:read('a') f:close() return t end
    pass() pass() pass() pass()
    check(published() == nil, 'a map whose list has not stayed the same for five passes publishes nothing (a half-loaded map must not replace the real list)')
    pass()
    local section = published() and maps.parse(published()).Survival_1
    check(section and #section.portals == 2 and #section.arrivals == 2, 'five passes later the map has published its two portals and its two arrival points')
    local names = {}
    for _, p in ipairs(section and section.portals or {}) do names[#names + 1] = p.name end
    table.sort(names)
    check(table.concat(names, ',') == 'Yankee,Zulu', 'with their names')
    local pz
    for _, p in ipairs(section and section.portals or {}) do if p.name == 'Zulu' then pz = p end end
    check(pz and pz.built and pz.powered and near(pz.gate.x, 40256) and near(pz.gate.y, 0) and near(pz.gate.half, 195.5, 1) and near(pz.gate.fy, 1) and pz.x == 40256,
        'a portal is published with its gate (the middle of its opening, the way it faces) and its state')
    check(logged('Hagga Basin: 2 portals published for the other maps'), 'and the log says so')
    local text1 = published()
    pass() pass() pass() pass() pass() pass()
    check(published() == text1, 'nothing changed: the file is not written again')
    -- a change is published after five quiet passes, but not during a map change
    zulu.m_PlaceableDisplayCustomName = text('Zulu2')
    pass() pass() pass() pass()
    check(published() == text1, 'a renamed console: not yet published after four passes')
    pass()
    check(published() ~= text1 and published():find('Zulu2', 1, true), 'after five it is')
    local text2 = published()
    for _, h in ipairs(loadMapHooks) do h() end -- the next map is loading: for ten seconds nothing is published
    zulu.m_PlaceableDisplayCustomName = text('Zulu3')
    for _ = 1, 8 do pass() end
    check(published() == text2, 'ten seconds after a map change nothing is published')
    clock = clock + 11
    for _ = 1, 5 do pass() end
    check(published() ~= text2 and published():find('Zulu3', 1, true), 'afterwards it is')
    zulu.m_PlaceableDisplayCustomName = text('Zulu')
    for _ = 1, 5 do pass() end
    check(logged('Hagga Basin: 2 arrival points loaded; they replace the saved list'), 'the log says the visit read two arrival points')
    -- a map none of whose arrival points is loaded (the Deep Desert entered by taxi, 2026-12-13): its portals are published all the same, with no arrival
    -- points of their own (the portals use the shipped list), and after a minute of looking the log says none was loaded
    local survival = world.GetFullName
    local aKeep = {}
    for i = #arrivalComps, 1, -1 do aKeep[#aKeep + 1] = table.remove(arrivalComps, i) end
    world.GetFullName = function() return 'World /Game/Dune/Maps/Arrakis/DeepDesert_1/DeepDesert_1.DeepDesert_1' end
    local before = published()
    for _, h in ipairs(loadMapHooks) do h() end -- the player came into the map
    clock = clock + 11
    for _ = 1, 7 do pass() end
    local deep = maps.parse(published()).DeepDesert_1
    check(deep and #deep.portals == 2 and #deep.arrivals == 0, 'a map with no arrival point loaded publishes its portals, and no arrival points')
    check(maps.parse(published()).Survival_1 and #maps.parse(published()).Survival_1.arrivals == 2, 'the other map\'s section is not touched')
    check(not logged('Deep Desert: no arrival point is loaded here'), 'the look goes on for a minute before it is called a failure')
    clock = clock + 61
    pass()
    check(logged('Deep Desert: no arrival point is loaded here'), 'then the log says that none was loaded')
    -- the next visit finds two: the whole list is written; the one after finds none: the written list stays
    for _, h in ipairs(loadMapHooks) do h() end
    clock = clock + 11
    for _, a in ipairs(aKeep) do arrivalComps[#arrivalComps + 1] = a end
    for _ = 1, 7 do pass() end
    check(#maps.parse(published()).DeepDesert_1.arrivals == 2 and logged('Deep Desert: 2 arrival points loaded; they replace the saved list'), 'a visit that finds points writes them')
    for i = #arrivalComps, 1, -1 do table.remove(arrivalComps, i) end
    for _, h in ipairs(loadMapHooks) do h() end
    clock = clock + 11
    for _ = 1, 7 do pass() end
    clock = clock + 61
    for _ = 1, 7 do pass() end
    check(#maps.parse(published()).DeepDesert_1.arrivals == 2, 'a later visit that finds none leaves the list')
    -- back to Hagga Basin as the rest of the test has it
    local f0 = io.open(mapsFile, 'w') f0:write(before) f0:close()
    world.GetFullName = survival
    for _, a in ipairs(aKeep) do arrivalComps[#arrivalComps + 1] = a end
    for _, h in ipairs(loadMapHooks) do h() end
    clock = clock + 11
    zulu.m_PlaceableDisplayCustomName = text('Zulu')
    for _ = 1, 6 do pass() end

    -- the portals of another map, as that map last published them
    local other = maps.publish(published(), 'PolarCap_1', {
        { id = '7 7 7', name = 'Ice base', x = 130000, y = -190000, z = 5000, built = true, powered = true,
            gate = { x = 130000, y = -190000, z = 5000, fx = 0, fy = 1, half = 195, height = 272, yaw = 90 } },
    }, { { name = 'Overland_to_PolarCap_N1', x = 136413, y = -192898, z = 5576 } })
    local f = io.open(mapsFile, 'w') f:write(other) f:close()
    pass()
    local remote
    for _, p in ipairs(C.last) do if p.remote then remote = p end end
    check(#C.last == 3 and remote and remote.id == 'PolarCap_1:7 7 7' and remote.label == 'Polar Sink', 'the console list has the other map\'s portal, with its map')
    check(head(zulu) == 'Zulu\nTo: Yankee' and head(yankee) == 'Yankee\nTo: Zulu', 'with nothing picked a console keeps a destination on its own map (the other map\'s portal sorts first by title)')

    -- a console the game has not loaded is not seen: while the player is far from it, it stays in the published list
    pawn.pos = { X = 0, Y = 0, Z = 0 } -- 400 m from Zulu
    for i = #consolesInWorld, 1, -1 do if consolesInWorld[i] == zulu then table.remove(consolesInWorld, i) end end
    local text0 = published()
    for _ = 1, 7 do pass() end
    local kept = maps.parse(published()).Survival_1
    check(kept and #kept.portals == 2, 'a console that is not seen while the player is 400 m away stays in the published list')
    check(published() == text0, 'and the file is left alone')
    consolesInWorld[#consolesInWorld + 1] = zulu
    -- a demolished console is gone from it when the player is near
    pawn.pos = { X = 44000, Y = 0, Z = 0 }
    for i = #consolesInWorld, 1, -1 do if consolesInWorld[i] == yankee then table.remove(consolesInWorld, i) end end
    for _ = 1, 7 do pass() end
    kept = maps.parse(published()).Survival_1
    check(kept and #kept.portals == 1 and kept.portals[1].name == 'Zulu', 'a console that is missing while the player stands 40 m from its place was demolished: it is dropped from the list')
    check(maps.parse(published()).PolarCap_1 and #maps.parse(published()).PolarCap_1.portals == 1, 'the other map\'s section is kept')
    pass()
    check(head(zulu) == 'Zulu\nTo: Polar Sink: Ice base', 'with no other portal on its map a console goes to the other map\'s')
    check(spawned[#spawned].mid.colours[#spawned[#spawned].mid.colours].v.G == 1.0, 'with power at both ends and the fuel here the shield is green')

    -- walking in: the trip to another map is the game's, started by interworld (here a stub)
    local movesBefore, takenBefore = #pawn.moves, #taken
    seconds = seconds + 10
    walk(40256, -80, 90) walk(40256, 40, 90)
    check(#departs == 1 and departs[1].trip.to.id == remote.id and departs[1].trip.to.remote and departs[1].trip.from.name == 'Zulu' and departs[1].cost == 10 and #departs[1].take == 1
        and departs[1].take[1].portal.actor == zulu and departs[1].take[1].amount == 10 and departs[1].info.kind == 'player', 'a step through it starts a trip to the other map: the price, the fuel to take, who goes')
    check(#pawn.moves == movesBefore and #taken == takenBefore, 'nobody is moved here and no fuel is taken now (the game\'s dialog comes first)')
    walk(40256, -80, 90, 0.05) walk(40256, 40, 90, 0.05)
    check(#departs == 1, 'stepping back and forth at once asks nothing again')
    -- refused: a sentence, nobody moved
    walk(40256, 600, 90, 5) walk(40256, 700, 90, 5)
    departResult = { false, 'the game is waiting for your answer' }
    said = {}
    walk(40256, 60, 90, 2) walk(40256, -40, 90)
    check(#departs == 2 and #pawn.moves == movesBefore and said[#said] == 'Zulu: the game is waiting for your answer' and logged('Zulu: the game is waiting for your answer, nobody moved'),
        'when interworld refuses, the player is told why and nobody moves')
    departResult = { true }
    -- the other end has no power (as last published): red, said, nothing started
    local dead = maps.parse(other)
    dead.PolarCap_1.portals[1].powered = false
    local g = io.open(mapsFile, 'w') g:write(maps.serialize(dead)) g:close()
    pass()
    check(spawned[#spawned].mid.colours[#spawned[#spawned].mid.colours].v.r == 1.0, 'the other end has no power as last published: red')
    walk(40256, 600, 90, 5) walk(40256, 700, 90, 5)
    said = {}
    walk(40256, 60, 90, 2) walk(40256, -40, 90)
    check(#departs == 2 and said[#said] == 'Zulu: Polar Sink: Ice base has no power', 'and walking in says so, without starting a trip')
    -- the other map's portals are never counted as fuel here
    check(logged('Zulu: portal frame') ~= nil, 'the local frame is still reported')
    os.time = realTime
    os.remove(mapsFile)
end

os.remove(file)
print(string.format('Portals world tests: %d checks passed%s', passed, failed > 0 and (', ' .. failed .. ' FAILED') or ''))
if failed > 0 then for _, l in ipairs(logs) do print('  log: ' .. l) end end
os.exit(failed == 0 and 0 or 1)
