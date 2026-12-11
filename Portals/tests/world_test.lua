-- Offline test for Portals/Scripts/world.lua, opening.lua and shield.lua through consoles.lua, against a fake game: lua5.4
-- Portals/tests/world_test.lua (from the repository root). Pillars, arcs and consoles stand about; the box sweep, the power circuits and the
-- spawned shield are fakes that record what the mod asked of them.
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
function FindAllOf(cls)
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
local controlYaw = 10
local pawn = object({ pos = { X = 0, Y = 0, Z = 0 }, yaw = 10, moves = {} })
pawn.IsA = function(_, cls) return cls == CHARACTER end
pawn.K2_GetActorLocation = function(self) return self.pos end
pawn.K2_GetActorRotation = function(self) return { Pitch = 0, Yaw = self.yaw, Roll = 0 } end
pawn.K2_TeleportTo = function(self, at, rot)
    if refuse > 0 then refuse = refuse - 1 return false end
    self.pos, self.yaw = { X = at.X, Y = at.Y, Z = at.Z }, rot.Yaw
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
function RegisterHook() return 1, 2 end
local loadMapHooks = {}
function RegisterLoadMapPreHook(fn) loadMapHooks[#loadMapHooks + 1] = fn end

local file = os.tmpname()
os.remove(file)
local C = dofile('Portals/Scripts/consoles.lua')
-- the fuel: Spice Residue by console (a hundred each unless a test says otherwise), and what the mod took
local W = dofile('Portals/Scripts/world.lua')
local fuelIn, fuelDefault, taken = {}, 100, {}
local function fuelOf(actor) local v = fuelIn[actor] if v == nil then v = fuelDefault end return v end
W.fuelOf = function(p) return fuelOf(p.actor) end
local said = {}
C.start({ log = log, file = file, world = W, say = function(t) said[#said + 1] = t return true end, take = function(p, n)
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
check(#pawn.moves == 3 and near(pawn.moves[3].at.Y, 130 + 60) and logged('the exact spot was refused: spot 2'), 'a refused arrival spot: the next one 60 cm further out')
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
-- a blocked arrival costs nothing
refuse = 4
walk(8256, 300, 90, 2) walk(8256, 60, 90) walk(8256, -20, 90)
check(#pawn.moves == 4 and #taken == 5 and logged('the way out is blocked'), 'when every arrival spot is blocked the fuel stays')
refuse = 0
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
local function vehicleOf(names, x, y, z)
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
        self.center = { x = at.X - self.offset.x, y = at.Y - self.offset.y, z = at.Z - self.offset.z }
        self.yaw = rot.Yaw
        self.moves[#self.moves + 1] = { at = at, rot = rot }
        return true
    end
    v.GetVelocity = function(self) return self.vel end
    v.AddImpulse = function(self, impulse, a, b)
        self.vel = { X = self.vel.X + impulse.X / 20, Y = self.vel.Y + impulse.Y / 20, Z = self.vel.Z + impulse.Z / 20 }
        self.pushes[#self.pushes + 1] = impulse
    end
    v.pivotAfter = function(self, cx, cy, cz, turn) -- where the pivot goes for a middle at cx, cy, cz and a vehicle turned by `turn` degrees
        local a = math.rad(turn)
        return cx + self.offset.x * math.cos(a) - self.offset.y * math.sin(a), cy + self.offset.x * math.sin(a) + self.offset.y * math.cos(a), cz + self.offset.z
    end
    vehiclesInWorld[#vehiclesInWorld + 1] = v
    return v
end
local function drive(v, x, y, z, dt)
    seconds = seconds + (dt or 0.05)
    v.center = { x = x, y = y, z = z }
    loops[2].fn()
end
-- sets a vehicle down somewhere without it driving there: the player's pawn is something else for a poll, so the next poll starts a new track
local nothing = object({ IsA = function() return false end })
local function place(v, x, y)
    seconds = seconds + 2
    current = nothing
    loops[2].fn()
    v.center = { x = x, y = y, z = 100 }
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
refuse = 4
through(bike, 8256, -300, 40)
check(#bike.moves == nMoves and #taken == nT and logged('the way out is blocked') and bike.driver.collision == true, 'every arrival spot refused: the bike stays, no fuel taken, the driver\'s collision is on')
refuse = 0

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
check(logged('90 Spice Residue for the trip') and logged('carrying BP_ContainerVehicle_C: now at'), 'the log says the load and where it is now')

-- a Carrier with a load that has no price takes nobody
local drone = vehicleOf({ 'BP_HunterSeeker_C', 'DuneVehicle' }, 8256, -300, -100)
drone.m_HarnessParent = carrier
box.m_HarnessParent = nil
nMoves, nT = #carrier.moves, #taken
through(carrier, 8256, -2000, 40)
check(#carrier.moves == nMoves and #taken == nT and logged('Left: BP_HunterSeeker_C cannot be carried through a portal, nobody moved'), 'a load with no price: the Carrier is not moved')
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

os.remove(file)
print(string.format('Portals world tests: %d checks passed%s', passed, failed > 0 and (', ' .. failed .. ' FAILED') or ''))
if failed > 0 then for _, l in ipairs(logs) do print('  log: ' .. l) end end
os.exit(failed == 0 and 0 or 1)
