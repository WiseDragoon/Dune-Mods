-- Dropship (PROTOTYPE, single-player): a newly built Carrier looks, collides and moves like the Sardaukar dropship.
--
-- What the dressing route does to a vehicle of the base class (rules.CLASS_PREFIX: the Scout ornithopter since 0.1.15, the Carrier before; persistence id >= rules.FIRST_ID; older ones are left alone):
--   1. SHAPES: its own simulation shapes (the root box and the three ImmediatePhysics* shapes) are switched off and the ship's thin
--      plate added, BEFORE the game builds the vehicle's physics body, which it does at the vehicle's first wake. A shape flagged
--      bUseInImmediatePhysics joins the simulation only if it exists then (measured 2026-12-15; later additions are ignored).
--      Nothing else is done at that moment: the first build (BUILD 1) loaded and attached the ship's meshes from inside BeginPlay
--      while the world loaded, and the game thread spun at 100 % for minutes (2026-12-15).
--   2. LOOKS, at least 2 s later, from the once-a-second sweep: the seven skeletal ship parts are attached to the root, at one pivot,
--      ship nose = Carrier nose, each with its collision off BEFORE its mesh is set, and the ship's animation controller on each; seven
--      hidden static copies of the parts give the player something solid to walk into; the Carrier's own look (everything hangs under
--      its `Mesh`) is shrunk to nothing and that Mesh (which carries the pilot, the camera and the lights) moves into the cockpit.
--   3. EVERY SECOND, for each dropship: the animation switches follow the flight mode, the pilot and the boost (rules.flags), and the
--      solid copies are off while somebody drives (the game will not let the pilot out otherwise) and on when nobody does.
-- When: the shapes from the Carrier's BeginPlay (a blueprint function: it can only be hooked once its class is loaded, so the hook
-- is registered when the first ornithopter object appears), or from the sweep for a vehicle that was missed.
--
-- RULE: check valid(o) before using any object from a property, a lookup or a function's return. UE4SS's GetFName, GetClass and
-- GetOuter on a null object crash the game, and pcall cannot catch that (it did, twice, in DevBridge probes of 2026-12-15).
-- CRASH GUARD: every call into the game that this mod makes at world load runs inside step(): it writes "ABOUT <step>" to trail.log
-- before and "OK <step>" after. If the last line of the previous run's trail is an ABOUT, the game died inside that step: this run does
-- nothing (a hook that crashes at world load would crash every launch). Delete trail.log to try again. events.log (this run only)
-- holds the facts: what was converted, when, by which path, whether it was still asleep, what failed.
local TAG = '[Dropship] '
local ROOT = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/Scripts/[^/]+$')
local rules = dofile(ROOT .. '/Scripts/rules.lua')
-- The floor trace is WiseCore's (Scripts/shared/floor.lua, found by NativeSharedFolder). Without a WiseCore that has it the landing gear cannot work, so loading
-- stops and says why.
local floorLoaded, floor = pcall(function() return dofile(NativeSharedFolder() .. '/floor.lua') end)
if not floorLoaded or type(floor.under) ~= 'function' then
    error('Dropship: WiseCore\'s shared floor.lua is not available (' .. (floorLoaded and 'it is too old' or tostring(floor)) .. '): is WiseCore installed and up to date?', 0)
end
local TRAIL = ROOT .. '/trail.log'
local EVENTS = ROOT .. '/events.log'

local IDENTITY = { Translation = { X = 0, Y = 0, Z = 0 }, Rotation = { X = 0, Y = 0, Z = 0, W = 1 }, Scale3D = { X = 1, Y = 1, Z = 1 } }
local NO_TURN = { Pitch = 0, Yaw = 0, Roll = 0 }
local ZERO = { X = 0, Y = 0, Z = 0 }

local function log(text) print(TAG .. text .. '\n') end
local function valid(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end
local function call(f) local ok, v = pcall(f) if ok then return v end return nil end

local function append(path, text)
    local f = io.open(path, 'a')
    if f then f:write(os.date('!%H:%M:%S'), ' ', text, '\n') f:flush() f:close() end
end
local function event(text) append(EVENTS, text) end

-- The trail is written twice a second for as long as the game runs (the sweep), so it is cut back to its last 100 lines now and then.
local trailLines = 0
local function trail(text)
    append(TRAIL, text)
    trailLines = trailLines + 1
    if trailLines < 400 then return end
    local keep = {}
    local r = io.open(TRAIL, 'r')
    if not r then return end
    for line in r:lines() do
        keep[#keep + 1] = line
        if #keep > 100 then table.remove(keep, 1) end
    end
    r:close()
    local w = io.open(TRAIL, 'w')
    if w then w:write('BUILD ', rules.BUILD, '\n', table.concat(keep, '\n'), '\n') w:close() end
    trailLines = #keep
end

-- ---- the crash guard --------------------------------------------------------------------------------------------
local disabled = false
do
    local f = io.open(TRAIL, 'r')
    if f then
        local first, last
        for line in f:lines() do first = first or line last = line end
        f:close()
        -- a trail of an older build says nothing about this one (a new build is a new try)
        if first == 'BUILD ' .. rules.BUILD then
            disabled = last ~= nil and last:match('^%S+ ABOUT ') ~= nil
            if disabled then log('OFF: the last run stopped inside "' .. last:gsub('^%S+ ABOUT ', '') .. '". Delete ' .. TRAIL .. ' to try again.') end
        end
    end
    if not disabled then
        local w = io.open(TRAIL, 'w')
        if w then w:write('BUILD ', rules.BUILD, '\n') w:close() end
        w = io.open(EVENTS, 'w')
        if w then w:close() end
    end
end

-- Runs one call into the game: ABOUT before, OK or FAILED after (a Lua error is caught; a crash leaves the ABOUT line).
local function step(label, f)
    trail('ABOUT ' .. label)
    local ok, err = pcall(f)
    trail((ok and 'OK ' or 'FAILED ') .. label)
    if not ok then event('FAILED ' .. label .. ': ' .. tostring(err)) end
    return ok
end

-- ---- game helpers -----------------------------------------------------------------------------------------------
-- Every component of the vehicle of an engine class, as a list.
local function componentList(v, classPath)
    local out = {}
    local cls = StaticFindObject(classPath)
    if not valid(cls) then return out end
    local list = call(function() return v:K2_GetComponentsByClass(cls) end)
    if list == nil then return out end
    local function take(c) if valid(c) then out[#out + 1] = c end end
    if type(list) == 'table' then
        for _, c in ipairs(list) do take(call(function() return c:get() end) or c) end
    else
        call(function() list:ForEach(function(_, e) take(call(function() return e:get() end)) end) end)
    end
    return out
end

-- Every scene component of the vehicle, by name.
local function components(v)
    local out = {}
    for _, c in ipairs(componentList(v, '/Script/Engine.SceneComponent')) do
        local n = call(function() return c:GetFName():ToString() end)
        if n then out[n] = c end
    end
    return out
end

-- A new component of a class, attached to `parent` (at its socket, if one is given), at a place in the parent's frame.
local function addPart(v, classPath, parent, at, turn, socket)
    local cls = StaticFindObject(classPath)
    if not (valid(cls) and valid(parent)) then return nil end
    local c = call(function() return v:AddComponentByClass(cls, true, IDENTITY, false) end)
    if not valid(c) then return nil end
    c:K2_AttachToComponent(parent, socket or NAME_None, 0, 0, 0, false) -- keep relative: `at` is in the parent's frame
    c:K2_SetRelativeLocationAndRotation(at, turn or NO_TURN, false, {}, false)
    return c
end

-- One skeletal ship part (SK_SDS_<part>) as a new component of the vehicle, under `parent` at `at`: its collision off BEFORE its mesh is set.
-- Each call into the game is a step of the crash guard. Returns the component, nil when a step failed. Both routes make their parts here.
local function makePart(v, part, parent, at, turn, socket)
    local mesh, c
    step('load ' .. part, function()
        mesh = LoadAsset(rules.meshPath(part))
        if not valid(mesh) then error('not loaded') end
    end)
    if not valid(mesh) then return nil end
    step('add ' .. part, function()
        c = addPart(v, '/Script/Engine.SkeletalMeshComponent', parent, at, turn, socket)
        if not valid(c) then error('no component') end
    end)
    if not valid(c) then return nil end
    step('collision ' .. part, function() c:SetCollisionEnabled(0) end) -- the looks do not collide
    step('mesh ' .. part, function()
        if not pcall(function() c:SetSkeletalMeshAsset(mesh) end) then c:SetSkeletalMesh(mesh, true) end
    end)
    -- A part made in code was drawn in its coarsest level of detail (LOD 4: flat panels and big triangles) however near the player was; forced to the
    -- finest (the argument counts from 1) it matches the same mesh placed by the game (measured 2026-12-16 on the Chassis).
    step('detail ' .. part, function() c:SetForcedLOD(1) end)
    return c
end

-- One hidden static copy of a ship part (SM_Env_Prop_Veh_SDS_<part>), under `parent` like makePart's: the kit's own convex hulls with the Carrier's own
-- collision profile, which is the collision the player and the torch meet (the skeletal parts have none). Both routes make theirs here. Returns the
-- component, nil when a step failed.
local function makeSolid(v, part, parent, at, turn, socket)
    local mesh, c
    step('load solid ' .. part, function()
        mesh = LoadAsset(rules.solidPath(part))
        if not valid(mesh) then error('not loaded') end
    end)
    if not valid(mesh) then return nil end
    step('add solid ' .. part, function()
        c = addPart(v, '/Script/Engine.StaticMeshComponent', parent, at, turn, socket)
        if not valid(c) then error('no component') end
        c:SetCollisionEnabled(0)
    end)
    if not valid(c) then return nil end
    step('solid mesh ' .. part, function()
        c:SetStaticMesh(mesh)
        c:SetVisibility(false, false)
        c:SetHiddenInGame(true, false)
    end)
    step('solid collision ' .. part, function() c:SetCollisionProfileName(FName(rules.SOLID_PROFILE), true) end)
    return c
end

-- The ship's own animation controller on a part (each part skins its own mesh to the shared skeleton, so each needs it). Loaded once.
local controller
local function giveController(c, part)
    if not valid(controller) then
        step('load the animation controller', function()
            controller = LoadAsset(rules.ANIM_CLASS)
            if not valid(controller) then error('not loaded') end
        end)
    end
    if not valid(controller) then return end
    step('animation ' .. part, function()
        c:SetAnimClass(controller)
        c:SetAnimationMode(0) -- 0: the animation blueprint
    end)
end

-- A part's controller anew, at the start of its clock. The parts of one ship stay together only on one clock (each runs its own sway), and a part
-- made later would start at 0 while the others are further on: so when one appears, every part's controller is made again. Single-node mode drops
-- the instance; setting the class again makes a fresh one.
local function restartController(c, part)
    step('animation reset ' .. part, function() c:SetAnimationMode(1) end)
    giveController(c, part)
end

local function persistenceId(v)
    local pc = call(function() return v.m_VehiclePersistenceComponent end)
    if not valid(pc) then return nil end
    local id = call(function() return pc.UID.UID end)
    if type(id) == 'number' then return id end
    return nil
end

-- A vehicle's instance name (the last part of its full name): what the passes remember it by.
local function instanceName(v)
    local name = call(function() return v:GetFullName() end)
    if type(name) ~= 'string' then return nil end
    return name:match('([^%.%s]+)$') or name
end

-- The dropship's speed cap (the vehicle's own m_TerminalVelocitySpeed, 250 on a Carrier: it cut a modifier of 2 at 249.9, measured 2026-12-16).
-- Raised above a boosted speed so the boost shows in the speed (and flies). Written with the shapes and again with the looks.
local function setTopSpeed(v)
    v.m_TerminalVelocitySpeed = rules.TERMINAL_SPEED
end

-- The flight speed is 135 km/h times the forward modifier of the Carrier's wing data asset, and that asset is the game's, shared by every
-- Carrier (the ship's own copy assigned to its config changed nothing: the game reads the shared one). So the modifier is raised only
-- while a dropship has a pilot and put back the moment it has none (or is gone): the user's own Carrier flies as always.
local wing = { owner = nil, asset = nil, normal = nil } -- normal: the asset's own modifier, put back when the pilot leaves
local function wingRelease()
    if valid(wing.asset) then call(function() wing.asset.m_ForwardSpeedModifier = wing.normal or rules.WING_NORMAL end) end
    wing.owner, wing.asset, wing.normal = nil, nil, nil
end
local function wingFor(name, v, pilotIn)
    if pilotIn and wing.owner ~= name then
        local asset = call(function() return v.m_OrnithopterConfig.m_LocomotionModifierDataAsset end)
        if valid(asset) then
            wingRelease() -- (another dropship had it)
            local normal = call(function() return asset.m_ForwardSpeedModifier end)
            call(function() asset.m_ForwardSpeedModifier = rules.FORWARD end)
            -- (a value that is already the raised one was left so by an earlier run of this mod: the game's own is the constant)
            if type(normal) ~= 'number' or math.abs(normal - rules.FORWARD) < 1e-6 then normal = nil end
            wing.owner, wing.asset, wing.normal = name, asset, normal
        end
    elseif not pilotIn and wing.owner == name then
        wingRelease()
    end
end

-- ---- the conversion ---------------------------------------------------------------------------------------------
local done = {}    -- vehicles looked at, by instance name
local shaped = {}  -- vehicles whose shapes are in, by instance name: the time they were
local dressed = {} -- vehicles whose looks are in
local ships = {}   -- dressed vehicles, by instance name: what the every-second pass needs (see tick)
local waiting = {} -- vehicles without a persistence id yet: passes spent waiting
local DRESS_AFTER = 2 -- seconds between the shapes and the looks

-- The looks. Not from BeginPlay: see the header.
local function dress(v, name)
    local root = call(function() return v.RootComponent end)
    if not valid(root) then return end
    local comps = components(v)
    event('dress ' .. name)
    local ship = { v = v, mesh = comps.Mesh, parts = {}, solids = {} }
    ships[name] = ship

    local at = rules.offset()
    for _, part in ipairs(rules.PARTS) do
        local c = makePart(v, part, root, at)
        if valid(c) then
            giveController(c, part)
            ship.parts[#ship.parts + 1] = { name = part, c = c }
        end
    end

    -- the player's collision: hidden static copies of the parts (the skeletal ones cannot block the player)
    for _, part in ipairs(rules.PARTS) do
        local c = makeSolid(v, part, root, at)
        if valid(c) then ship.solids[#ship.solids + 1] = c end
    end

    step('top speed again', function() setTopSpeed(v) end) -- (the same write as with the shapes: in case that one was too early to hold)

    step('hide the Carrier', function()
        local mesh = comps.Mesh
        if valid(mesh) then
            local s = rules.HIDE_SCALE
            mesh:SetRelativeScale3D({ X = s, Y = s, Z = s })
            mesh:K2_SetRelativeLocationAndRotation(rules.MESH_AT, NO_TURN, false, {}, false)
        end
    end)
    event('dressed ' .. name)
end

-- Every second, for a dressed ship: the animation switches, the clock, the solid copies.
local function setClock(ship, rate)
    for _, p in ipairs(ship.parts) do
        if valid(p.c) then p.c.GlobalAnimRateScale = rate end
    end
end
-- ---- the landing gear on the floor (the why and the numbers: rules.lua) -----------------------------------------------------
-- The foot-tip bones of the Locomotion part (FNames, read once).
local function footTips(ship)
    if ship.tips then return ship.tips end
    local tips = {}
    for _, p in ipairs(ship.parts) do if p.name == 'Locomotion' then ship.loco = p.c end end
    if valid(ship.loco) then
        local n = call(function() return ship.loco:GetNumBones() end) or 0
        for i = 0, n - 1 do
            local nm = call(function() return ship.loco:GetBoneName(i) end)
            local text = nm ~= nil and call(function() return nm:ToString() end) or nil
            if rules.isFootTip(text) then tips[#tips + 1] = nm end
        end
    end
    ship.tips = tips
    return tips
end

-- The foot tips as a plane over the Locomotion part's pivot, in the ship's frame; nil when anything cannot be read.
local function footPlane(ship)
    local tips = footTips(ship)
    if #tips < 6 or not valid(ship.loco) or not valid(ship.v) then return nil end
    local heading = call(function() return ship.v:K2_GetActorRotation() end)
    local pivot = call(function() return ship.loco:K2_GetComponentLocation() end)
    if heading == nil or pivot == nil then return nil end
    local points = {}
    for _, nm in ipairs(tips) do
        local at = call(function() return ship.loco:GetSocketLocation(nm) end)
        if at == nil then return nil end
        points[#points + 1] = rules.toShip(heading, { X = at.X - pivot.X, Y = at.Y - pivot.Y, Z = at.Z - pivot.Z })
    end
    return rules.plane(points)
end

-- Every part turned and lifted the same, about its pivot (they all sit at one).
local function setLevel(ship, pitch, roll, lift)
    local at = ship.base or rules.offset() -- (the dressing route's pivot, or the place a native ship's looks stand at)
    for _, p in ipairs(ship.parts) do
        if valid(p.c) then p.c:K2_SetRelativeLocationAndRotation({ X = at.X, Y = at.Y, Z = at.Z + lift }, { Pitch = pitch, Yaw = 0, Roll = roll }, false, {}, false) end
    end
    ship.level = { pitch = pitch, roll = roll, lift = lift }
end

local function degrees(plane) return math.deg(math.atan(plane.b)), math.deg(math.atan(plane.c)) end

-- How far the looks must rise for the foot that reaches deepest to stand rules.FEET_OVER over the floor under it (negative: they must sink); nil when no foot has a floor.
-- The constants of the place (rules.REST_Z, NATIVE_LIFT) are only where the looks start: the user's first Scout test had the feet 154 cm in the air.
local function floorLift(ship)
    local need
    for _, nm in ipairs(footTips(ship)) do
        local p = call(function() return ship.loco:GetSocketLocation(nm) end)
        if p == nil then return nil end
        local ground = floor.under(ship.v, p.X, p.Y, p.Z) -- (3 m over the foot to 9 m under it, the ship itself ignored)
        if ground ~= nil then
            local lift = ground + rules.FEET_OVER - p.Z
            if need == nil or lift > need then need = lift end
        end
    end
    if need ~= nil and math.abs(need) > rules.MAX_FLOOR_STEP then return nil end
    return need
end

-- The clock has stopped with the gears out: measure the feet, turn the ship level if it is tilted, lift it onto the floor. The turn's
-- direction is checked by measuring again (the other way is tried if the first one made no difference): a wrong guess costs one try.
local function levelFeet(ship, name)
    local was = ship.level or { pitch = 0, roll = 0, lift = 0 }
    ship.level = was
    local before = footPlane(ship)
    if before == nil then event('feet of ' .. name .. ': cannot be read') return end
    local plane, turned = before, 'level already'
    if rules.tilt(before) > rules.LEVEL_OK then
        turned = 'the turn did not help, left as it was'
        for _, sign in ipairs({ ship.sign or 1, -(ship.sign or 1) }) do
            local turn = rules.levelTurn(before, sign)
            setLevel(ship, was.pitch + turn.pitch, was.roll + turn.roll, was.lift)
            local after = footPlane(ship)
            if after and rules.tilt(after) < rules.tilt(before) * 0.5 then plane, ship.sign, turned = after, sign, 'turned' break end
        end
        if turned ~= 'turned' then setLevel(ship, was.pitch, was.roll, was.lift) end
    end
    -- The plane is measured over the part's own pivot, so lifting the parts does not move it: the lift is this measurement's own, never
    -- added to the last pass's (adding them let the ship climb about 30 cm a landing, 2 m after nine, 2026-12-16).
    local need = floorLift(ship)
    local lift = need ~= nil and ship.level.lift + need or rules.TIP_Z - plane.dz -- (the floor itself; the plane's own height when no floor was found)
    if math.abs(lift - ship.level.lift) > 0.5 then setLevel(ship, ship.level.pitch, ship.level.roll, lift) end
    local final = footPlane(ship) or plane
    local bp, br = degrees(before)
    local fp, fr = degrees(final)
    event(string.format('feet of %s: pitch %.2f roll %.2f deg, %.1f cm at the pivot; %s, lifted to %.1f cm (was %.1f, %s); now pitch %.2f roll %.2f deg, %.1f cm',
        name, bp, br, before.dz, turned, ship.level.lift, was.lift, need ~= nil and string.format('%.1f cm to the floor', need) or 'no floor found', fp, fr, final.dz))
end

-- The player's character after the pilot left the seat of the Carrier `v`: the first player controller's pawn, if it is not the Carrier itself.
local function putOnTheGround(v)
    local shipName = call(function() return v:GetFullName() end)
    for _, pc in ipairs(FindAllOf('PlayerController') or {}) do
        if valid(pc) then
            local pawn = call(function() return pc:K2_GetPawn() end)
            if valid(pawn) and call(function() return pawn:GetFullName() end) ~= shipName then
                local origin = call(function() return v:K2_GetActorLocation() end)
                local heading = call(function() return v:K2_GetActorRotation() end)
                local here = call(function() return pawn:K2_GetActorLocation() end)
                local facing = call(function() return pawn:K2_GetActorRotation() end)
                if origin == nil or heading == nil or here == nil then return false end
                local spot = rules.exitSpot(origin, heading.Yaw, here)
                pawn:K2_TeleportTo(spot, facing or NO_TURN)
                event(string.format('the player left %s: put on the ground at %.0f %.0f %.0f', tostring(call(function() return v:GetFullName() end)), spot.X, spot.Y, spot.Z))
                return true
            end
            return false
        end
    end
    return false
end

-- What the seat asks of the hull's solid parts (the dressing route's hidden copies and the native handles alike). The game refuses to let the pilot
-- out of the seat while the solid parts are on (measured 2026-12-15), so their collision is off while somebody drives and on otherwise; it leaves the
-- pilot where the seat is, which is inside the hull, so when the pilot has just left the seat the character is put on the ground beside the hull, before
-- the solid parts come on. The controller may not be on the character yet: tried again next second, a few times. `state` keeps what the rules remember.
local function seatRules(state, v, pilotIn, solids)
    if state.pilotWas == true and not pilotIn then state.leaving = 3 end
    state.pilotWas = pilotIn
    if state.leaving and state.leaving > 0 and not pilotIn then
        if putOnTheGround(v) then state.leaving = nil else state.leaving = state.leaving - 1 end
    end
    local solid = rules.solidsOn(pilotIn)
    if state.solidsOn ~= solid then
        for _, c in ipairs(solids) do
            if valid(c) then c:SetCollisionEnabled(solid and 3 or 0) end -- 3: query and physics
        end
        state.solidsOn = solid
    end
end

-- The controller's switches and the clock of a ship's parts (ship.parts: { name, c }): the user's plan for gears, drives, hull and exits (rules.flags) follows
-- the game's flight mode, which the Carrier's own animation instance (ship.mesh) keeps current, the pilot, and the boost (read from the speed against
-- `cruise`, the speed the ship holds unboosted). After a change the clock runs just long enough to play it and then stops; `onSettled` is called on the
-- pass after it stopped.
local function animate(ship, name, v, pilotIn, cruise, onSettled)
    local mode
    if valid(ship.mesh) then
        local ai = call(function() return ship.mesh:GetAnimInstance() end)
        if valid(ai) then mode = call(function() return ai.FlightMode end) end
    end
    local kmh = call(function() return v:GetSpeedInKilometersPerHour() end)
    if type(kmh) == 'number' and kmh > (ship.peak or 0) then ship.peak = kmh end
    ship.boost = rules.boosting(ship.boost, mode, kmh, cruise)
    local flags = rules.flags(mode, ship.boost)

    if not rules.sameFlags(ship.flags, flags) then
        local first = ship.flags == nil
        local instances, all = {}, true
        for _, p in ipairs(ship.parts) do
            local ai = valid(p.c) and call(function() return p.c:GetAnimInstance() end) or nil
            if valid(ai) then instances[#instances + 1] = ai else all = false end
        end
        if #instances > 0 then
            for _, ai in ipairs(instances) do
                for k, val in pairs(flags) do ai[k] = val end
            end
            setClock(ship, first and rules.CLOCK.fast or rules.CLOCK.play)
            ship.running, ship.fast, ship.changed = true, first, os.time()
            if all then ship.flags = flags end -- a part without its controller yet: the same switches are tried again next pass
            event(string.format('%s mode=%s pilot=%s boost=%s kmh=%s peak=%s cruise=%s: gears %s, drives %s, hull %s, exits %s', name, tostring(mode), tostring(pilotIn),
                tostring(ship.boost), tostring(kmh and math.floor(kmh)), tostring(ship.peak and math.floor(ship.peak)), tostring(cruise),
                tostring(flags.bExtendGears), tostring(flags.bOpenDrives), tostring(flags.bOpenHull), tostring(flags.bOpenExit_L)))
            ship.peak = 0 -- the highest speed since the last line
        end
    end
    if ship.running and os.time() - ship.changed >= (ship.fast and rules.CLOCK.fastSeconds or rules.CLOCK.seconds) then
        setClock(ship, rules.CLOCK.stopped)
        ship.running = false
        ship.settle = true -- the pose is frozen: the feet are measured on the next pass
    elseif ship.settle and not ship.running then
        ship.settle = nil
        if onSettled then onSettled() end
    end
end

local function tick(name)
    local ship = ships[name]
    local v = ship.v
    if not valid(v) then
        if wing.owner == name then wingRelease() end
        ships[name] = nil
        return
    end
    local pilotIn = call(function() return v.m_bIsPossessed end) == true
    wingFor(name, v, pilotIn)
    animate(ship, name, v, pilotIn, rules.TOP_SPEED, function()
        if ship.flags and ship.flags.bExtendGears then levelFeet(ship, name) end
    end)

    seatRules(ship, v, pilotIn, ship.solids)
end

-- Called from inside a step() of the caller (the hook or the sweep): its reads are covered by that step's ABOUT line.
local function convert(v, how)
    if disabled or not valid(v) then return end
    local name = instanceName(v)
    if not name then return end
    if done[name] then
        if shaped[name] and not dressed[name] and how == 'sweep' and os.time() - shaped[name] >= DRESS_AFTER then
            dressed[name] = true
            dress(v, name)
        end
        return
    end
    local class = call(function() return v:GetClass():GetFName():ToString() end)
    if type(class) ~= 'string' or class:sub(1, #rules.CLASS_PREFIX) ~= rules.CLASS_PREFIX then done[name] = true return end
    local root = call(function() return v.RootComponent end)
    if not valid(root) then return end -- not built yet: the next pass
    local id = persistenceId(v)
    if type(id) ~= 'number' or id <= 0 then
        -- a vehicle just built may not have its id yet: look again next pass (a number of times), then give up on it
        waiting[name] = (waiting[name] or 0) + 1
        if waiting[name] == 1 then event('no persistence id yet for ' .. name .. ' (' .. how .. ')') end
        if waiting[name] >= 30 then done[name] = true event('gave up on ' .. name .. ': no persistence id') end
        return
    end
    local yes, why = rules.wanted(class, id)
    if not yes then
        done[name] = true
        event('kept ' .. name .. ' (' .. tostring(id) .. '): ' .. why)
        log('kept ' .. name .. ' as it was (' .. why .. ')')
        return
    end
    if call(function() return root:GetFName():ToString() end) ~= 'Chassis' then
        done[name] = true
        event('skipped ' .. name .. ': root is not the Chassis box')
        return
    end
    done[name] = true
    local sleeping = call(function() return v:GetPhysicsSleeping() end)
    event('convert ' .. name .. ' id=' .. tostring(id) .. ' via ' .. how .. ' asleep=' .. tostring(sleeping))
    log('turning ' .. name .. ' (id ' .. tostring(id) .. ') into a dropship, via ' .. how .. (sleeping == true and '' or ' (already awake: its physics body may exist, the ship shapes would not count)'))
    local comps = components(v)

    local ok = step('shapes', function()
        local own = {}
        for _, n in ipairs(rules.OWN_SHAPES) do own[n] = true end
        for n, c in pairs(comps) do
            if own[n] and call(function() return c.bUseInImmediatePhysics end) == true then c.bUseInImmediatePhysics = false end
        end
        for _, s in ipairs(rules.shapes()) do
            local box = addPart(v, '/Script/Engine.BoxComponent', root, s.loc)
            if not valid(box) then error('no box for ' .. s.name) end
            box:SetBoxExtent(s.half, true)
            box:SetCollisionProfileName(FName('VehicleImmediatePhysicsCollision'), true)
            box.bUseInImmediatePhysics = true
        end
    end)
    if ok then
        shaped[name] = os.time()
        event('shaped ' .. name)
    end
    step('top speed', function() setTopSpeed(v) end)
end

-- ---- the parts as modules --------------------------------------------------------------------------------------------------
-- A part welded onto a Carrier is a module the game builds from a row (WiseCore/rows.lua): a static component named like the slot, with the
-- part's static kit mesh, which the torch can aim at. The kit's static and skeletal parts share one frame, so a part's look goes where its
-- handle is. Each second, for each Carrier: the static components whose mesh is a kit part are the handles (not the hidden shadow proxy that
-- carries the same mesh); each is hidden (and its decal components), and the skeletal part is shown in its place, made on first sight. The
-- look hangs under the handle's PARENT, not under the handle, with the handle's own socket and relative place: the game destroys a handle when
-- its part is torched off, and a destroyed component hands its children to its parent, which left the look standing on the Carrier (measured
-- 2026-12-16: a look orphaned so sat exactly where the handle had been). A part whose handle is gone has its look hidden, never destroyed.
-- The looks have the ship's animation controller (see animations below): its switches follow the flight mode, and its clock stops after each change
-- (with the clock running the ship bobs, idle switch off or not: bIdle false, clock rate 1, still bobbing, measured 2026-12-16).
local natives = {} -- vehicles with parts, by instance name: { v, looks = { part -> { c, shown } } }
local bases = {} -- instance name -> is it a vehicle of the base class

-- Where a handle stands in its parent: its socket, relative place and relative scale, read from the component (plain tables), or nothing
-- where a read fails (the origin, no turn, no socket, scale 1).
local function placeOf(c)
    local function xyz(t, a, b, c3) -- a copy as a plain table, when all three parts are numbers
        if t == nil or type(t[a]) ~= 'number' or type(t[b]) ~= 'number' or type(t[c3]) ~= 'number' then return nil end
        return { [a] = t[a], [b] = t[b], [c3] = t[c3] }
    end
    return {
        socket = call(function() return c.AttachSocketName end),
        at = call(function() return xyz(c.RelativeLocation, 'X', 'Y', 'Z') end),
        turn = call(function() return xyz(c.RelativeRotation, 'Pitch', 'Yaw', 'Roll') end),
        scale = call(function() return xyz(c.RelativeScale3D, 'X', 'Y', 'Z') end),
    }
end

local function isBase(v, name)
    if bases[name] == nil then
        local class = call(function() return v:GetClass():GetFName():ToString() end)
        if type(class) ~= 'string' then return false end -- (asked again next pass)
        bases[name] = class:sub(1, #rules.CLASS_PREFIX) == rules.CLASS_PREFIX
    end
    return bases[name]
end

-- The module table's row names in the order a vehicle's module list counts them (ModuleRowIdx), read once the table is loaded.
local rowNames
local function moduleRowNames()
    if rowNames then return rowNames end
    for _, t in ipairs(call(function() return FindAllOf('DataTable') end) or {}) do
        if valid(t) and call(function() return t:GetFName():ToString() end) == rules.CHASSIS_TABLE then
            local names, n = {}, 0
            local ok = call(function() t:ForEachRow(function(key) names[n] = tostring(key) n = n + 1 end) return true end) -- (the key is a Lua string here, measured 2026-12-16)
            if ok and n > 0 then rowNames = names return names end
        end
    end
    return nil
end

-- Has the vehicle the module `row` in its module list (the part's own item put it there: rules.OWN)?
local function hasModule(v, row)
    local names = moduleRowNames()
    if not names then return false end
    local items = call(function() return v.m_VehicleModules.m_Items end)
    local count = items and call(function() return items:GetArrayNum() end) or 0
    for k = 1, count do
        if names[call(function() return items[k].ModuleRowIdx end)] == row then return true end
    end
    return false
end

-- The vehicle's handles: part -> { c, name, parent, place, decals, propagate }, and the list of the handles that are not the part's own (a part welded
-- into two slots, as the Locomotion can be: the look goes where the first handle by name is, the others are only hidden).
local function handlesOf(v)
    local handles, extras, others = {}, {}, {}
    for _, c in ipairs(componentList(v, '/Script/Engine.StaticMeshComponent')) do
        local cname = call(function() return c:GetFName():ToString() end)
        local mesh = call(function() return c.StaticMesh end)
        local part = valid(mesh) and rules.partOfStatic(call(function() return mesh:GetFName():ToString() end)) or nil
        -- (no static handle for the Chassis and the Hull, the parts whose handle is the game's own skeletal component: a static mesh with their kit mesh is the hidden
        -- copy this mod made for the player's collision, which stays on the ship when the part is torched off; taken for the handle it kept the look shown, 2026-12-17)
        if cname and part and not rules.OWN[part] and not rules.isProxy(cname) then
            local parent = call(function() return c:GetAttachParent() end)
            if valid(parent) then
                local h = { c = c, name = cname, part = part, parent = parent, place = placeOf(c), decals = {}, propagate = true, solid = true }
                if handles[part] and handles[part].name < cname then
                    extras[#extras + 1] = h
                else
                    if handles[part] then extras[#extras + 1] = handles[part] end
                    handles[part] = h
                end
            end
        elseif cname then
            others[#others + 1] = { c = c, name = cname }
        end
    end
    for _, other in ipairs(others) do
        for _, h in pairs(handles) do
            if rules.isDecalOf(h.name, other.name) then h.decals[#h.decals + 1] = other.c end
        end
    end
    -- The parts whose handle is the game's own skeletal component (rules.OWN): the look takes the place every module has, under the Scout's own mesh. The
    -- Chassis mesh has the other parts under it and is hidden alone; the Hull's `Body` has nothing that must stay under it, and is not moved (its sockets are
    -- what a wing aims by), and a part's decals are not its own.
    local comps -- (the vehicle's components by name, listed only for a vehicle that has one of the parts)
    for _, part in ipairs(rules.OWN_PARTS) do
        local own = rules.OWN[part]
        if not handles[part] and hasModule(v, own.row) then
            comps = comps or components(v)
            local c, mesh = nil, comps.Mesh
            if own.comp then
                c = comps[own.comp]
            else
                for _, k in ipairs(componentList(v, '/Script/Engine.SkeletalMeshComponent')) do
                    local asset = call(function() return k.SkeletalMeshAsset end)
                    local kname = call(function() return k:GetFName():ToString() end)
                    if kname and not rules.isPreview(kname) and valid(asset) and call(function() return asset:GetFName():ToString() end) == own.skeletal then c = k break end
                end
            end
            if valid(c) and valid(mesh) then
                local cname = call(function() return c:GetFName():ToString() end) or own.comp
                handles[part] = { c = c, name = cname, parent = mesh, place = { socket = FName(rules.MODULE_SOCKET), at = rules.nativeShift() }, decals = {}, propagate = c ~= mesh, solid = false }
            end
        end
    end
    return handles, extras
end

-- Hides a handle. The static handles are hidden with everything under them (the game hangs the module's extension meshes, such as the cockpit's
-- glass and interior or the boost's exhaust flames, under the handle: they would show through the look), each pass, since they can be made
-- after the handle. The chassis mesh has the other parts under it and is hidden alone.
local function hide(c, propagate)
    if propagate then
        call(function() c:SetVisibility(false, true) end)
    elseif call(function() return c:IsVisible() end) ~= false then
        call(function() c:SetVisibility(false, false) end)
    end
end

-- A component the game has just hung on its module socket stands at the socket's origin (a welded part's handle, the previews of the empty slots), 5 m
-- above where the ship's floor is: it is moved once, to the ship's place (rules.nativeShift), with its turn kept. One anywhere else (already moved,
-- or placed by the game) is left alone. Returns whether it moved.
local function lower(c, cname, shift)
    local at = call(function() return c.RelativeLocation end)
    local turn = call(function() return c.RelativeRotation end)
    if not (at and turn and type(at.X) == 'number' and type(at.Y) == 'number' and type(at.Z) == 'number') then return false end
    if math.abs(at.X) >= 1 or math.abs(at.Y) >= 1 or math.abs(at.Z) >= 1 then return false end
    return step('lower ' .. cname, function()
        c:K2_SetRelativeLocationAndRotation(shift, { Pitch = turn.Pitch, Yaw = turn.Yaw, Roll = turn.Roll }, false, {}, false)
    end)
end

-- The parts that collide (the static handles, the previews of the empty slots, the hidden copies of the Chassis and the Hull) stand where the looks stand: the
-- same lift and turn the levelling found (setLevel moves only the looks), and in the pose the looks are in (rules.PARKED: the kit's meshes are the open ship's).
-- `pieces` is a list of { c = the component, part = its part }. Only a component that is already at the ship's place in x and y (lower() or makeSolid put
-- it there), or at that place shifted by its part's pose, is moved, so nothing the game placed elsewhere is touched. The first Scout test had the looks 72 cm
-- over their collision, the 0.1.17 test the roof 3.9 m over the closed ship's.
local function near2(rel, p) return math.abs(rel.X - p.X) < 2 and math.abs(rel.Y - p.Y) < 2 end
local function followLevel(ship, pieces)
    local lv, at = ship.level, ship.base
    if not (lv and at) then return end
    for _, piece in ipairs(pieces) do
        local c = piece.c
        if valid(c) then
            local pose = rules.PARKED[piece.part] or ZERO
            local want = { X = at.X + pose.X, Y = at.Y + pose.Y, Z = at.Z + pose.Z + lv.lift }
            local rel = call(function() return c.RelativeLocation end)
            local turn = call(function() return c.RelativeRotation end)
            if rel and turn and type(rel.X) == 'number' and type(rel.Y) == 'number' and type(rel.Z) == 'number' and type(turn.Pitch) == 'number'
                and (near2(rel, at) or near2(rel, want))
                and (math.abs(rel.X - want.X) > 0.5 or math.abs(rel.Z - want.Z) > 0.5 or math.abs(turn.Pitch - lv.pitch) > 0.01 or math.abs(turn.Roll - lv.roll) > 0.01) then
                step('follow the level', function() c:K2_SetRelativeLocationAndRotation(want, { Pitch = lv.pitch, Yaw = turn.Yaw, Roll = lv.roll }, false, {}, false) end)
            end
        end
    end
end

-- The meshes the game hangs under a part (the cockpit's glass and interior, the boost's exhaust flames, the hull's interior) are the Scout's own and small, and
-- they keep their collision while the parts' look and kit copies are the ship's: they stand as invisible walls in the middle of the ship's landing gear, a
-- metre off the floor (the first Scout test: the character collided with nothing in sight on one side and walked into the model on the other). Their
-- collision is off, whenever it is on (the game may turn it on again).
local function quietChildren(v, handles)
    local parents = {}
    for _, h in pairs(handles) do
        if h.propagate then parents[h.name] = true end
    end
    for _, c in ipairs(componentList(v, '/Script/Engine.StaticMeshComponent')) do
        local par = call(function() return c:GetAttachParent() end)
        local pname = valid(par) and call(function() return par:GetFName():ToString() end) or nil
        if pname and parents[pname] and call(function() return c:GetCollisionEnabled() end) ~= 0 then
            step('no collision ' .. tostring(call(function() return c:GetFName():ToString() end)), function() c:SetCollisionEnabled(0) end)
        end
    end
end

-- The interaction component (the prompt and the radial menu hang on it), its detection box and the trigger shape take the ship's size and middle
-- (rules.INTERACT_BOXES, INTERACT_POINT): looked up once, checked every pass (the game may make them again). The detection box is the component's child, so it sits
-- on it (the same place as the trigger shape, which is the root's child).
local function interactionBoxes(mine, v)
    if not mine.boxes then
        local comps, found = components(v), {}
        for _, n in ipairs(rules.INTERACT_BOXES) do if valid(comps[n]) then found[#found + 1] = comps[n] end end
        if #found == 0 then return end
        mine.boxes, mine.point = found, comps[rules.INTERACT_POINT]
    end
    local want = rules.interactBox()
    local function near(rel, at) return rel and type(rel.X) == 'number' and math.abs(rel.X - at.X) < 1 and math.abs(rel.Y - at.Y) < 1 and math.abs(rel.Z - at.Z) < 1 end
    local point = mine.point
    if valid(point) and not near(call(function() return point.RelativeLocation end), want.at) then
        step('interaction point', function() point:K2_SetRelativeLocation(want.at, false, {}, false) end)
    end
    -- the ship's side of the game's distance test for the menu's lines (the player's side: playerReach; the enter lines are answered by the hook below whatever the distance)
    if valid(point) and call(function() return point.m_MaxInteractionDistance end) ~= rules.INTERACT_REACH then
        step('interaction reach', function() point.m_MaxInteractionDistance = rules.INTERACT_REACH end)
    end
    for _, c in ipairs(mine.boxes) do
        if valid(c) then
            local ext = call(function() return c.BoxExtent end)
            local parent = call(function() return c:GetAttachParent() end)
            local parentName = valid(parent) and call(function() return parent:GetFName():ToString() end) or nil
            local at = parentName == rules.INTERACT_POINT and rules.INTERACT_BOX_AT or want.at -- (on the interaction component: beside the trigger shape, not on it)
            if not (ext and type(ext.X) == 'number' and math.abs(ext.X - want.half.X) < 1 and math.abs(ext.Z - want.half.Z) < 1)
                or not near(call(function() return c.RelativeLocation end), at) then
                step('interaction box', function()
                    c:SetBoxExtent(want.half, true)
                    c:K2_SetRelativeLocation(at, false, {}, false)
                end)
            end
        end
    end
end

-- The player's side of that test (rules.INTERACT_REACH): `PlayerInteractionComponent.m_InteractionMaximumDistance` of the player's character is the game's 500 cm, which cuts Refuel and
-- Manage off at 5 m from the ship's box whatever the ship's own reach is. It is the player's for every piece, so it is raised only while a dropship is near and put back after
-- (the way wingFor treats the wing asset). Checked every pass; a write only when something has to change.
local reach = { normal = nil } -- the player's own value, remembered when it is first raised
local function playerReach()
    local pawn
    for _, pc in ipairs(FindAllOf('PlayerController') or {}) do
        if valid(pc) then pawn = call(function() return pc:K2_GetPawn() end) break end
    end
    local pic = valid(pawn) and call(function() return pawn.m_PlayerInteractionComponent end) or nil -- (nothing while the vehicle is the pawn)
    if not valid(pic) then return end
    local now = call(function() return pic.m_InteractionMaximumDistance end)
    if type(now) ~= 'number' then return end
    local near = false
    local here = call(function() return pawn:K2_GetActorLocation() end)
    if here ~= nil then
        for _, mine in pairs(natives) do
            local at = valid(mine.v) and call(function() return mine.v:K2_GetActorLocation() end) or nil
            if at ~= nil and rules.nearShip(here, at) then near = true break end
        end
    end
    if near and now ~= rules.INTERACT_REACH then
        reach.normal = now
        step('player reach', function() pic.m_InteractionMaximumDistance = rules.INTERACT_REACH end)
    elseif not near and now == rules.INTERACT_REACH then
        step('player reach back', function() pic.m_InteractionMaximumDistance = reach.normal or rules.PLAYER_REACH end)
    end
end

-- The speed: the dropship's cap (a property of the Carrier) and, while somebody flies it, the shared wing asset's forward modifier (the dressing route's
-- wingFor: put back the moment the pilot leaves), which together give the cruise of rules.TOP_SPEED and a boost up to the cap.
local function speed(v, name, pilotIn)
    if call(function() return v.m_TerminalVelocitySpeed end) ~= rules.TERMINAL_SPEED then step('top speed', function() setTopSpeed(v) end) end
    wingFor(name, v, pilotIn)
end

-- The cockpit (rules.MESH_PLACE, SEAT_AT, ARM_AT, CAMERA_BACK). The Scout's own Mesh goes, once, where its driver socket (the pilot's character hangs on it: the
-- pilot seat component does nothing for the pilot) lands in the cockpit, as the Carrier ship's does. Everything the game hangs under the Mesh moves with it, the parts
-- included (rules.nativeShift takes that out of their place), so nothing else is placed before this is done: returns whether it is. The rest is a step of its own,
-- tried a few times: the seat goes to the Carrier ship's place, the camera arm's pivot to the cockpit and the camera back along the view axis. A failure there leaves
-- the ship placed and shown.
local function cockpit(mine)
    local comps = components(mine.v)
    if not mine.meshMoved then
        local mesh = comps.Mesh
        if not valid(mesh) then
            if not mine.cockpitTold then
                mine.cockpitTold = true
                event('the Mesh of ' .. instanceName(mine.v) .. ' is not there yet: nothing is placed')
            end
            return false
        end
        if not step('mesh to the cockpit', function() mesh:K2_SetRelativeLocation(rules.MESH_PLACE, false, {}, false) end) then return false end
        mine.meshMoved = true
        event('the Mesh of ' .. instanceName(mine.v) .. ' is moved so that the pilot sits in the cockpit')
    end
    if mine.cockpit or (mine.cockpitTries or 0) >= 3 then return true end
    local seat, arm, cam = comps.PilotSeat, comps.SpringArm, comps.Camera
    if not (valid(seat) and valid(arm) and valid(cam)) then
        if not mine.seatTold then
            mine.seatTold = true
            event(string.format('the seat, arm and camera of %s cannot be set yet: PilotSeat %s, SpringArm %s, Camera %s', instanceName(mine.v), tostring(valid(seat)), tostring(valid(arm)), tostring(valid(cam))))
        end
        return true
    end
    mine.cockpitTries = (mine.cockpitTries or 0) + 1
    mine.arm, mine.cam = arm, cam
    if step('cockpit', function()
        seat:K2_SetRelativeLocation(rules.SEAT_AT, false, {}, false)
        arm:K2_SetRelativeLocation(rules.armPlace(), false, {}, false)
        cam:K2_SetRelativeLocation({ X = -rules.CAMERA_BACK, Y = 0, Z = 0 }, false, {}, false)
    end) then
        mine.cockpit, mine.cameraFixes = true, 0
        event('the pilot seat, the camera arm and the camera of ' .. instanceName(mine.v) .. ' are moved to the cockpit place')
    end
    return true
end

-- The pilot can only get out where the game finds an exit spot: it looks for ground under the seat's exit sockets, which hang on the Mesh (rules.EXIT_GROUND_DEPTH). With
-- the Mesh in the cockpit they are too high for the game's 500 cm, so the pilot could not leave the seat (0.1.18 test). Written once the Mesh is moved, read back, three tries.
local function exitCheck(mine)
    if mine.exitChecked or (mine.exitTries or 0) >= 3 then return end
    local seat = components(mine.v).PilotSeat
    if not valid(seat) then return end
    local at = call(function() return seat.m_ExitLocationGroundCheckDepth end)
    if type(at) == 'number' and at >= rules.EXIT_GROUND_DEPTH then
        mine.exitChecked = true
        return
    end
    mine.exitTries = (mine.exitTries or 0) + 1
    if step('exit ground check', function() seat.m_ExitLocationGroundCheckDepth = rules.EXIT_GROUND_DEPTH end) then
        mine.exitChecked = true
        event(string.format('the exit ground check of %s now reaches %.0f cm (it was %s)', instanceName(mine.v), rules.EXIT_GROUND_DEPTH, tostring(at)))
    end
end

-- The game puts the arm back at the vehicle's m_InitialSpringarmLocation each time the pilot gets in: it holds the cockpit place too (written, and read back each pass,
-- at most three tries: a write that fails must not stop the rest).
local function initialArm(mine)
    local want = rules.armPlace()
    local at = call(function() return mine.v.m_InitialSpringarmLocation end)
    if at and type(at.X) == 'number' and math.abs(at.X - want.X) < 1 and math.abs(at.Y - want.Y) < 1 and math.abs(at.Z - want.Z) < 1 then return end
    if (mine.initialArmTries or 0) >= 3 then return end
    mine.initialArmTries = (mine.initialArmTries or 0) + 1
    step('initial arm place', function() mine.v.m_InitialSpringarmLocation = want end)
end

-- The arm and the camera stay where the cockpit put them: what the game moves is put back, and written to the events (the first few times), with where it was
-- (the camera went back and forth in the 0.1.17 test, the game rewriting what the mod wrote every second). What the game's arm length is while somebody flies is
-- written at each pilot-in too.
local function camera(mine, pilotIn)
    local arm, cam = mine.arm, mine.cam
    if not (mine.cockpit and valid(arm) and valid(cam)) then return end
    initialArm(mine)
    local want = rules.armPlace()
    local armAt = call(function() return arm.RelativeLocation end)
    local camAt = call(function() return cam.RelativeLocation end)
    local armOff = not (armAt and type(armAt.X) == 'number' and math.abs(armAt.X - want.X) < 1 and math.abs(armAt.Y - want.Y) < 1 and math.abs(armAt.Z - want.Z) < 1)
    local camOff = not (camAt and type(camAt.X) == 'number' and math.abs(camAt.X + rules.CAMERA_BACK) < 1 and math.abs(camAt.Y) < 1 and math.abs(camAt.Z) < 1)
    if armOff or camOff then
        mine.cameraFixes = (mine.cameraFixes or 0) + 1
        if mine.cameraFixes <= 5 then
            event(string.format('camera of %s moved by the game (pilot %s): arm at %s, camera at %s; put back (%d)', instanceName(mine.v), tostring(pilotIn),
                armAt and string.format('%.0f %.0f %.0f', armAt.X, armAt.Y, armAt.Z) or '?', camAt and string.format('%.0f %.0f %.0f', camAt.X, camAt.Y, camAt.Z) or '?', mine.cameraFixes))
        end
        step('camera place', function()
            if armOff then arm:K2_SetRelativeLocation(want, false, {}, false) end
            if camOff then cam:K2_SetRelativeLocation({ X = -rules.CAMERA_BACK, Y = 0, Z = 0 }, false, {}, false) end
        end)
    end
    if pilotIn and not mine.cameraLogged then
        mine.cameraLogged = true
        local length = call(function() return arm.TargetArmLength end)
        local target = call(function() return arm.TargetOffset end)
        local socket = call(function() return arm.SocketOffset end)
        event(string.format('camera arm of %s: length %s, target offset %s, %s, %s, socket offset %s', instanceName(mine.v), tostring(length),
            tostring(target and call(function() return target.X end)), tostring(target and call(function() return target.Y end)), tostring(target and call(function() return target.Z end)),
            tostring(socket and call(function() return socket.X end))))
    elseif not pilotIn then
        mine.cameraLogged = nil
    end
end

-- The ground blast of the wings (dust around the ship) is hidden and stopped, whenever the game starts it again.
local function dust(mine)
    if not (mine.dust and #mine.dust > 0) or not valid(mine.dust[1]) then
        mine.dust = {}
        for _, c in ipairs(componentList(mine.v, '/Script/Niagara.NiagaraComponent')) do
            local asset = call(function() return c:GetAsset() end)
            if valid(asset) then
                local fname = call(function() return asset:GetFName() end)
                if fname ~= nil and rules.isDust(call(function() return fname:ToString() end)) then mine.dust[#mine.dust + 1] = c end
            end
        end
    end
    for _, c in ipairs(mine.dust) do
        if valid(c) then
            if call(function() return c:IsVisible() end) ~= false then call(function() c:SetVisibility(false, false) end) end
            if call(function() return c:IsActive() end) == true then call(function() c:Deactivate() end) end
        end
    end
end

-- The looks' animations: the dressing route's switches and clock (animate), on the looks that are shown. The parts' controllers are made again together
-- whenever a look appears (restartController), and a level already found (levelFeet) is put on all the parts again, the new one too. The boost is read
-- against the dropship's cruise (rules.TOP_SPEED).
local function animations(mine, name, shift, pilotIn)
    local parts = {}
    for _, part in ipairs(rules.PARTS) do
        local look = mine.looks[part]
        if look and look.shown and valid(look.c) then parts[#parts + 1] = { name = part, c = look.c } end
    end
    mine.parts, mine.base = parts, shift
    if #parts == 0 then return end
    if not valid(mine.mesh) then mine.mesh = components(mine.v).Mesh end
    if mine.restart then
        mine.restart = nil
        for _, p in ipairs(parts) do restartController(p.c, p.name) end
        setClock(mine, rules.CLOCK.stopped)
        mine.flags, mine.running, mine.settle, mine.tips, mine.loco = nil, false, nil, nil, nil
        if mine.level then setLevel(mine, mine.level.pitch, mine.level.roll, mine.level.lift) end
        event('the ' .. #parts .. ' parts of ' .. name .. ' start their animations together')
    end
    animate(mine, name, mine.v, pilotIn, rules.TOP_SPEED, function()
        if not (mine.flags and mine.flags.bExtendGears) then return end
        footTips(mine) -- (finds the Locomotion part)
        if valid(mine.loco) then levelFeet(mine, name) end
    end)
end

-- The game keeps a Carrier in assembly state (its physics off, the player cannot fly it) until all its mandatory modules are on, and a dropship has 7
-- of the schematic's 16: it never completes (read in game 2026-12-16: IsInAssemblyState true, the physics off; clearing the flag and running its change
-- notification switched the physics on and gave full flight). The ship counts as complete when all seven parts have a handle; the flag follows that,
-- both ways (a part torched off puts it back into assembly).
local function completeShip(handles)
    for _, part in ipairs(rules.PARTS) do
        if not handles[part] then return false end
    end
    return true
end

local function assembly(v, name, handles)
    local complete = completeShip(handles)
    local now = call(function() return v:IsInAssemblyState() end)
    if now == nil or now == (not complete) then return end
    step('assembly state', function()
        v.m_bIsInAssemblyState = not complete
        v:OnRep_IsInAssemblyState()
    end)
    event(string.format('%s: assembly state %s (%s of the %s parts)', name, complete and 'left' or 'entered', complete and 'all' or 'not all', #rules.PARTS))
end

-- ---- the player's collision on the bones (rules.hullBone) -------------------------------------------------------------
-- The convex hulls of a part's kit mesh, read once (every ship's are the same): a list of { box, verts }. The mesh is loaded one pass and read the next; nil
-- until then, false when it cannot be had (the part keeps the old solid copy).
local hullCache, hullTries = {}, {}
local function readHulls(part)
    if hullCache[part] ~= nil then return hullCache[part] end
    local path = rules.solidPath(part)
    local mesh = call(function() return StaticFindObject(path) end)
    hullTries[part] = (hullTries[part] or 0) + 1
    if not valid(mesh) then
        if hullTries[part] > 4 then hullCache[part] = false event('the kit mesh of ' .. part .. ' is not there: its collision stays the old copy') return false end
        step('load hulls ' .. part, function() LoadAsset(path) end)
        return nil
    end
    local hulls = {}
    local ok = step('read hulls ' .. part, function()
        local body = mesh.BodySetup
        if not valid(body) then error('no body setup') end
        for i = 1, #body.AggGeom.ConvexElems do
            local e = body.AggGeom.ConvexElems[i]
            local verts = {}
            for j = 1, #e.VertexData do
                local p = e.VertexData[j]
                verts[j] = { X = p.X, Y = p.Y, Z = p.Z }
            end
            local b = e.ElemBox
            hulls[#hulls + 1] = { verts = verts, box = { minX = b.Min.X, minY = b.Min.Y, minZ = b.Min.Z, maxX = b.Max.X, maxY = b.Max.Y, maxZ = b.Max.Z } }
        end
    end)
    if not ok or #hulls == 0 then hullCache[part] = false event('no hulls read from the kit mesh of ' .. part .. ': its collision stays the old copy') return false end
    hullCache[part] = hulls
    return hulls
end

-- One collider: a ProceduralMeshComponent on a bone of the part's look with the hulls of `group` (their vertices in that bone's frame). Its flag for complex
-- collision must be off BEFORE the first hull goes in (it is on by default, and the component then has no body); it blocks the player's channel only. Returns the
-- component, nil when a step failed (the component, if it was made, is left with its collision off).
local PROCEDURAL = '/Script/ProceduralMeshComponent.ProceduralMeshComponent'
local function makeCollider(v, look, group, part)
    local c
    local label = 'collider ' .. part .. ' ' .. group.bone
    local ok = step(label .. ' add', function()
        c = addPart(v, PROCEDURAL, look, ZERO, nil, FName(group.bone))
        if not valid(c) then c = nil error('no component') end
        c:SetCollisionEnabled(0)
        c.bUseComplexAsSimpleCollision = false
    end)
    if not ok or not valid(c) then return nil end
    ok = step(label .. ' hulls', function()
        c:ClearCollisionConvexMeshes()
        for _, verts in ipairs(group.shapes) do c:AddCollisionConvexMesh(verts) end
    end)
    ok = ok and step(label .. ' profile', function()
        c:SetCollisionProfileName(FName(rules.SOLID_PROFILE), true)
        c:SetCollisionResponseToAllChannels(0)
        c:SetCollisionResponseToChannel(rules.PAWN_CHANNEL, rules.BLOCK)
        for _, channel in ipairs(rules.TRACE_CHANNELS) do c:SetCollisionResponseToChannel(channel, rules.BLOCK) end
        c:SetCollisionEnabled(0) -- (the profile put it on: switched by the seat's rules, below)
    end)
    if not ok then call(function() c:SetCollisionEnabled(0) end) return nil end
    return c
end

-- The colliders of every part that has a look shown, at most rules.HULL_BUDGET new ones a pass, and what they and the old copies do: mine.hulls[part] = { look,
-- groups, made, comps, keys, finished, lost, on }. A part's colliders stop the player while the part is on the ship and nobody drives (rules.hullsOn), and block
-- the traces its old copies did (rules.TRACE_CHANNELS); when all of a part's are made the old copies of that part (the handle, the Chassis' and Hull's hidden copy,
-- the previews) let those through: the static ones all, the game's own `Mesh` and `Body` (they are the vehicle's physics) the player's channel only. The old copy
-- of a part stays what the torch's lookup is told (the part's handle); the colliders tell which part (torchLookup). A part that lost one keeps its old copy as
-- it was. mine.colliderPart: a collider's address -> its part, for the torch; mine.torchReady: every part with a handle has all its colliders. The game's previews of the empty wing slots are old copies too: each is the whole kit Locomotion
-- (60 hulls, the open pose), hidden but solid (read in game 2026-12-17: three of them stopped the player beside the ship), so they are `extras` of the part
-- and let the player through together with the handle.
local function hullColliders(mine, v, handles, extras, pilotIn)
    mine.hulls, mine.colliderPart = mine.hulls or {}, mine.colliderPart or {}
    local budget = rules.HULL_BUDGET
    for _, part in ipairs(rules.PARTS) do
        local look, h, hc = mine.looks[part], handles[part], mine.hulls[part]
        if hc and (not look or hc.look ~= look) then
            -- the look is gone or made again: its colliders hang on a dead look, switched off for good
            for _, c in ipairs(hc.comps) do if valid(c) then call(function() c:SetCollisionEnabled(0) end) end end
            for _, key in ipairs(hc.keys) do mine.colliderPart[key] = nil end
            mine.hulls[part], hc = nil, nil
        end
        if h and look and valid(look.c) and not hc then
            hc = { look = look, comps = {}, keys = {}, made = 0 }
            mine.hulls[part] = hc
        end
        if hc and h and not hc.finished and budget > 0 then
            local hulls = readHulls(part)
            if hulls == false then
                hc.finished, hc.lost = true, 1
            elseif hulls then
                hc.groups = hc.groups or rules.hullGroups(part, hulls)
                while budget > 0 and hc.made < #hc.groups do
                    hc.made, budget = hc.made + 1, budget - 1
                    local c = makeCollider(v, look.c, hc.groups[hc.made], part)
                    if c then
                        hc.comps[#hc.comps + 1] = c
                        hc.on = nil
                        local key = call(function() return c:GetAddress() end)
                        if key then hc.keys[#hc.keys + 1] = key mine.colliderPart[key] = part end
                    else
                        hc.lost = (hc.lost or 0) + 1
                    end
                end
                if hc.made >= #hc.groups then
                    hc.finished = true
                    event(string.format('%s on %s: %d colliders on its bones (%d hulls)%s', part, instanceName(v) or '?', #hc.comps, #hulls, hc.lost and (', ' .. hc.lost .. ' not made') or ''))
                end
            end
        end
        if hc then
            -- on while the part is on the ship (a torched-off part leaves no invisible walls) and nobody drives
            local want = rules.hullsOn(look.shown, pilotIn)
            if hc.on ~= want and #hc.comps > 0 then
                step(part .. ' colliders ' .. (want and 'on' or 'off'), function()
                    for _, c in ipairs(hc.comps) do if valid(c) then c:SetCollisionEnabled(want and 3 or 0) end end
                end)
                hc.on = want
            end
            if h and hc.finished and not hc.lost then
                local olds = { { c = h.c, quiet = h.solid } }
                if mine.solids[part] then olds[#olds + 1] = { c = mine.solids[part], quiet = true } end
                for _, e in ipairs(extras) do if e.part == part then olds[#olds + 1] = { c = e.c, quiet = true } end end
                for _, old in ipairs(olds) do
                    if valid(old.c) then
                        call(function()
                            if old.quiet then old.c:SetCollisionResponseToAllChannels(0) else old.c:SetCollisionResponseToChannel(rules.PAWN_CHANNEL, 0) end
                        end)
                    end
                end
            end
        end
    end
    -- what the torch's lookup needs: the part's handle to give, a component that is no module to give for nothing (a collider is none), and whether every part's
    -- colliders are all there to tell a part by
    local ready = next(handles) ~= nil
    mine.handleOf, mine.nothing = {}, nil
    for part, h in pairs(handles) do
        mine.handleOf[part] = h.c
        local hc = mine.hulls[part]
        if not (hc and hc.finished and not hc.lost) then ready = false end
        if hc and not valid(mine.nothing) then
            for _, c in ipairs(hc.comps) do if valid(c) then mine.nothing = c break end end
        end
    end
    mine.torchReady = ready
end

-- The torch's catcher (rules.CATCH): the Roof's handle, scaled up and moved so that the game's aim test finds the ship wherever the player aims at it, while the
-- Roof's colliders are all made and nobody drives; put back to the Roof's pose (and size) otherwise. What the handle was before is kept (mine.catch), because
-- the handles' places are read each pass and a look made while the handle is the catcher would be made at its size.
local function catcher(mine, handles, pilotIn)
    local h, hc, look = handles.Roof, mine.hulls.Roof, mine.looks.Roof
    local c = h and h.solid and h.c
    local lv, at = mine.level, mine.base
    if not (valid(c) and hc and hc.finished and not hc.lost and look and lv and at) then return end
    local turn = call(function() return c.RelativeRotation end)
    local scale = call(function() return c.RelativeScale3D end)
    if not (turn and type(turn.Yaw) == 'number' and scale and type(scale.X) == 'number') then return end
    local on = rules.isCatching(scale)
    if rules.hullsOn(look.shown, pilotIn) then
        local want = rules.catcherAt(at, lv.lift)
        local rel = call(function() return c.RelativeLocation end)
        if not on then
            mine.catch = { c = c, place = h.place }
            event('the Roof of ' .. (instanceName(mine.v) or '?') .. ' is the torch\'s catcher now') -- (once: the live log of 2026-12-17 had 114 of them in two minutes, one per move with the level)
        end
        if not on or not (rel and math.abs(rel.X - want.X) < 0.5 and math.abs(rel.Y - want.Y) < 0.5 and math.abs(rel.Z - want.Z) < 0.5) then
            step('catcher on', function()
                c:SetRelativeScale3D(rules.CATCH.scale)
                c:K2_SetRelativeLocationAndRotation(want, { Pitch = lv.pitch, Yaw = turn.Yaw, Roll = lv.roll }, false, {}, false)
            end)
        end
    elseif on then
        local pose = rules.PARKED.Roof
        local was = mine.catch and mine.catch.place.scale or { X = 1, Y = 1, Z = 1 }
        event('the Roof of ' .. (instanceName(mine.v) or '?') .. ' is back to its own size')
        step('catcher off', function()
            c:SetRelativeScale3D(was)
            c:K2_SetRelativeLocationAndRotation({ X = at.X + pose.X, Y = at.Y + pose.Y, Z = at.Z + pose.Z + lv.lift }, { Pitch = lv.pitch, Yaw = turn.Yaw, Roll = lv.roll }, false, {}, false)
        end)
        mine.catch = nil
    end
end

local function nativeParts(v)
    local name = instanceName(v)
    if not name or not isBase(v, name) then return end
    local handles, extras = handlesOf(v)
    local mine = natives[name]
    if not mine then
        if next(handles) == nil then return end
        mine = { v = v, looks = {}, parts = {} }
        natives[name] = mine
    end
    -- the Mesh goes to the cockpit first: the parts' places are counted from where it stands
    if not cockpit(mine) then return end
    exitCheck(mine)
    -- (the Roof's handle is read as it was before it became the catcher: a look made now stands at that place and size)
    if mine.catch and handles.Roof and valid(handles.Roof.c) and valid(mine.catch.c)
        and call(function() return handles.Roof.c:GetAddress() == mine.catch.c:GetAddress() end) then handles.Roof.place = mine.catch.place end
    -- the parts' places: each handle, and the previews of the empty slots (they show where a part would go), to the ship's place before a look is made
    local shift = rules.nativeShift()
    for _, h in pairs(handles) do
        if h.solid and lower(h.c, h.name, shift) then h.place.at = shift end
    end
    for _, e in ipairs(extras) do
        lower(e.c, e.name, shift) -- (the game hangs it at the socket's origin like the others, and it is solid)
        hide(e.c, e.propagate) -- (hidden with everything under it, its decals too)
    end
    for _, c in ipairs(componentList(v, '/Script/Engine.SkeletalMeshComponent')) do
        local cname = call(function() return c:GetFName():ToString() end)
        if cname and rules.isPreview(cname) then
            lower(c, cname, shift)
            -- the game shows the previews of the empty slots while the Carrier is in assembly state and leaves them when the mod takes it out of it: a complete
            -- ship hides them (the holographic wings in flight, seen 2026-12-16 after the Roof was welded again)
            if completeShip(handles) then hide(c, false) end
        end
    end
    for _, part in ipairs(rules.PARTS) do
        local h, look = handles[part], mine.looks[part]
        if look and not valid(look.c) then look, mine.looks[part] = nil, nil end
        -- a look shown that the game then hid (the Body look came out hidden after a world load, 2026-12-16, with its show event logged) is shown again
        if h and look and look.shown and call(function() return look.c:IsVisible() end) == false then
            look.shown = false
            look.hiddenByGame = (look.hiddenByGame or 0) + 1
            if look.hiddenByGame <= 3 then event('the ' .. part .. ' look on ' .. name .. ' was hidden by something else: shown again') end
        end
        local what = rules.lookAction(h ~= nil, look ~= nil, look ~= nil and look.shown == true)
        if h then
            hide(h.c, h.propagate)
            for _, d in ipairs(h.decals) do hide(d) end
        end
        if what == 'make' then
            local place = h.place
            local c = makePart(v, part, h.parent, place.at or ZERO, place.turn, place.socket)
            if valid(c) then
                if place.scale then step('scale ' .. part, function() c:SetRelativeScale3D(place.scale) end) end
                look = { c = c }
                mine.looks[part] = look
                what = 'show'
            end
        end
        if what == 'show' then
            -- (a look made under a hidden handle came out invisible: both are set, 2026-12-16)
            step('show ' .. part, function() look.c:SetVisibility(true, false) look.c:SetHiddenInGame(false, false) end)
            look.shown = true
            mine.restart = true -- (a part appeared: the parts' controllers start together again, below)
            event('shown ' .. part .. ' on ' .. name .. ' (handle ' .. h.name .. ')')
        elseif what == 'hide' then
            step('hide ' .. part, function() look.c:SetVisibility(false, false) end)
            look.shown = false
            event('hidden ' .. part .. ' on ' .. name .. ' (its handle is gone)')
        end
    end
    -- The collision of the parts that are the game's own component (the Chassis, the Hull): the game's mesh is hidden and the look has none, so the player
    -- would meet the hidden Scout part, not the ship. A hidden copy of the kit's part (its own convex hulls) takes the player's place, and the game's own
    -- component lets the player's channel through (only that one: the torch's trace still hits it, which is how the part is targeted and welded off; read and
    -- tried in game 2026-12-16 on the Chassis).
    mine.solids, mine.solidTries, mine.copyAway = mine.solids or {}, mine.solidTries or {}, mine.copyAway or {}
    for _, part in ipairs(rules.OWN_PARTS) do
        local h = handles[part]
        if h and mine.solids[part] == nil and (mine.solidTries[part] or 0) < 3 then
            mine.solidTries[part] = (mine.solidTries[part] or 0) + 1
            mine.solids[part] = makeSolid(v, part, h.parent, h.place.at, nil, h.place.socket)
            if valid(mine.solids[part]) then step(part .. ' lets the player through', function() h.c:SetCollisionResponseToChannel(rules.PAWN_CHANNEL, 0) end) end
        end
        -- a part torched off leaves its hidden copy standing as an invisible wall: it collides again when the part is welded again (the pilot rule decides which;
        -- the game's `Body` of a new weld is let through by hullColliders, as every pass)
        local copy = mine.solids[part]
        if valid(copy) then
            if not h and not mine.copyAway[part] then
                mine.copyAway[part] = true
                step(part .. ' copy off', function() copy:SetCollisionEnabled(0) end)
            elseif h and mine.copyAway[part] then
                mine.copyAway[part] = nil
                local piloted = call(function() return v.m_bIsPossessed end) == true
                step(part .. ' copy collides again', function() copy:SetCollisionEnabled(rules.solidsOn(piloted) and 3 or 0) end)
            end
        end
    end
    -- what the player collides with: { the component, its part }
    local pieces = {}
    for part, h in pairs(handles) do if h.solid then pieces[#pieces + 1] = { c = h.c, part = part } end end
    for _, e in ipairs(extras) do pieces[#pieces + 1] = { c = e.c, part = e.part } end
    for _, part in ipairs(rules.OWN_PARTS) do
        if handles[part] and valid(mine.solids[part]) then pieces[#pieces + 1] = { c = mine.solids[part], part = part } end
    end
    local solids = {}
    for _, piece in ipairs(pieces) do solids[#solids + 1] = piece.c end
    local pilotIn = call(function() return v.m_bIsPossessed end) == true
    speed(v, name, pilotIn)
    camera(mine, pilotIn)
    dust(mine)
    animations(mine, name, shift, pilotIn)
    followLevel(mine, pieces)
    quietChildren(v, handles)
    interactionBoxes(mine, v)
    assembly(v, name, handles)
    hullColliders(mine, v, handles, extras, pilotIn)
    catcher(mine, handles, pilotIn)
    if #solids > 0 then seatRules(mine, v, pilotIn, solids) end
end

-- ---- the torch's aim -----------------------------------------------------------------------------------------------------
-- The game asks the vehicle which module a component belongs to when its aim finds the component (rules.MODULE_LOOKUP). On foot, with every part's colliders
-- made, a ship of this mod answers with the part under the aim (rules.torchChoice): the lookup's component is replaced, before the game reads it, by that
-- part's handle, or by a collider (none is a module) when the aim strikes no part. The component the game asks about is one of two kinds:
--   * one of the ship's handles (the game's own geometry test found it, which is how the small Chassis and Hull spots and the catcher work): the part is the one
--     whose collider the mod's own line from the camera strikes;
--   * one of the ship's colliders (the game's own trace struck it: they block the torch's channel since 0.1.24, 2026-12-17 live log: the lookup was handed a
--     collider while the aim was on the ship away from the Chassis' small spot, and nothing was offered): the part is that collider's, no line needed.
-- Anything else is left as the game has it.
local viewer -- the player's controller, found once and again when it is gone

-- The part the player's aim strikes: false when the aim cannot be read (nobody on foot, no camera), else true and the part (nil: none of the ship's colliders).
local function aimedPart(mine)
    if not valid(viewer) then
        viewer = nil
        for _, pc in ipairs(FindAllOf('PlayerController') or {}) do if valid(pc) then viewer = pc break end end
    end
    local pawn = valid(viewer) and call(function() return viewer:K2_GetPawn() end) or nil
    local camera = valid(pawn) and call(function() return viewer.PlayerCameraManager end) or nil
    if not valid(camera) then return false end
    local from, turn = call(function() return camera:GetCameraLocation() end), call(function() return camera:GetCameraRotation() end)
    if not (from and turn) then return false end
    local struck = floor.along(pawn, from, rules.aimEnd(from, turn, rules.AIM_REACH), { pawn })
    if not valid(struck) then return true, nil end
    local key = call(function() return struck:GetAddress() end)
    local part = mine.colliderPart[key]
    if not part then
        -- the line strikes the game's own `Mesh` or `Body` (the Chassis' and the Hull's handle, which block the line where no collider stands in front of them):
        -- the aim is on that part itself, not on nothing (live, 2026-12-17: with the ray on `Mesh` the answer was "nothing" and only the spot where a collider
        -- stands in front of `Mesh` was offered)
        for p, c in pairs(mine.handleOf or {}) do
            if rules.OWN[p] and valid(c) and call(function() return c:GetAddress() end) == key then part = p end
        end
    end
    return true, part
end

local function torchLookup(self, component)
    local v = call(function() return self:get() end)
    local name = valid(v) and instanceName(v) or nil
    local mine = name and natives[name]
    if not mine or call(function() return v.m_bIsPossessed end) == true then return end
    local passed = call(function() return component:get() end)
    if not valid(passed) then return end
    local ready = mine.torchReady == true and valid(mine.nothing)
    local key, handle = call(function() return passed:GetAddress() end), false
    for _, c in pairs(mine.handleOf or {}) do
        if valid(c) and call(function() return c:GetAddress() end) == key then handle = true end
    end
    local struck = key ~= nil and mine.colliderPart[key] or nil -- (the part of a collider the game's own trace struck)
    local seen, part = false, nil
    if ready and handle then
        seen, part = aimedPart(mine)
    elseif ready and struck then
        seen, part = true, struck
    end
    if not seen then return end
    local others = false
    for p, c in pairs(mine.handleOf or {}) do if p ~= 'Chassis' and valid(c) then others = true end end
    local choice = rules.torchChoice(ready, handle or struck ~= nil, part, others)
    if choice == 'part' and valid(mine.handleOf[part]) then
        component:set(mine.handleOf[part])
    elseif choice == 'nothing' then
        component:set(mine.nothing)
    end
end
local torchFailures = 0
local function torchHook(self, component)
    local ok, err = pcall(torchLookup, self, component)
    if not ok and torchFailures < 3 then
        torchFailures = torchFailures + 1
        event('FAILED torch lookup: ' .. tostring(err))
    end
end

-- ---- getting in ------------------------------------------------------------------------------------------------------
-- The game polls "may this interaction be done" for what the player looks at, and answers no to every enter interaction of a vehicle with an empty mandatory
-- slot: the dropship fills 7 of the Scout's 11. For a vehicle this mod has parts on, the vehicle's and the pilot seat's enter interactions are turned to yes
-- (unless it has all its mandatory modules: then the game's own answer, whatever its reason, stands). The classes are told apart by address, once (rules.isEnter).
local enterClass = {} -- interaction class address -> is it an enter interaction
local function enterAllowed(self)
    local i = call(function() return self:get() end)
    if not valid(i) then return nil end
    local class = call(function() return i:GetClass() end)
    if not valid(class) then return nil end
    local addr = call(function() return class:GetAddress() end)
    if addr == nil then return nil end
    if enterClass[addr] == nil then
        local fname = call(function() return class:GetFName() end)
        enterClass[addr] = fname ~= nil and rules.isEnter(call(function() return fname:ToString() end)) == true
    end
    if not enterClass[addr] then return nil end
    local target = call(function() return i:GetTargetActor() end)
    if not valid(target) then return nil end
    local name = instanceName(target)
    if not (name and natives[name]) then return nil end
    if call(function() return target:HasAllMandatoryModules() end) ~= false then return nil end
    return true
end

-- ---- vulture mode ------------------------------------------------------------------------------------------------------
-- Left Shift toggles the vulture mode through an input action, not a function of the vehicle. While a dropship has its pilot the keys of that action are
-- blanked in the player's applied mappings (rules.VULTURE_ACTION); the originals are kept and put back when no dropship has a pilot (the game also rebuilds
-- the list from its assets whenever a vehicle context is added).
local vulture = { keys = {} } -- keys: array index -> key name, for the entries this mod blanked
local function mappings()
    local input = call(function() return FindFirstOf('DunePlayerInput') end)
    if not valid(input) then return nil end
    return call(function() return input.EnhancedActionMappings end)
end
local function actionOf(entry)
    local action = call(function() return entry.Action end)
    if not valid(action) then return nil end
    local fname = call(function() return action:GetFName() end)
    if fname == nil then return nil end
    return call(function() return fname:ToString() end)
end
local function keyOf(entry) return call(function() return entry.Key.KeyName:ToString() end) end
local function vultureKeys(piloted)
    local list = mappings()
    if list == nil then return end
    local count = call(function() return list:GetArrayNum() end)
    if type(count) ~= 'number' then return end
    if piloted then
        for i = 1, count do
            local entry = call(function() return list[i] end)
            if entry ~= nil and actionOf(entry) == rules.VULTURE_ACTION then
                local key = keyOf(entry)
                if key ~= nil and key ~= rules.NO_KEY then
                    vulture.keys[i] = key
                    step('vulture key off', function() entry.Key.KeyName = FName(rules.NO_KEY) end)
                end
            end
        end
    else
        for i, key in pairs(vulture.keys) do
            local entry = i <= count and call(function() return list[i] end) or nil
            if entry ~= nil and actionOf(entry) == rules.VULTURE_ACTION and keyOf(entry) == rules.NO_KEY then
                step('vulture key back', function() entry.Key.KeyName = FName(key) end)
            end
            vulture.keys[i] = nil
        end
    end
end

-- ---- when ------------------------------------------------------------------------------------------------------
local hooked, hookTries = false, 0
local function onBeginPlay(self)
    step('BeginPlay hook', function() convert(call(function() return self:get() end), 'BeginPlay') end)
end
local function tryHook()
    if hooked or disabled then return end
    hookTries = hookTries + 1
    -- the first registration from inside an object's construction is new ground: its ABOUT line is the guard for it
    if step('RegisterHook', function() RegisterHook(rules.BEGIN_PLAY, onBeginPlay) end) then
        hooked = true
        event('hooked BeginPlay after ' .. hookTries .. ' tries')
        log('hooked the Carrier\'s BeginPlay')
    end
end

if not disabled then
    if rules.DRESSING then
        -- the seam: an ornithopter object is being made, so its blueprint class is loaded, and its BeginPlay is still ahead
        NotifyOnNewObject(rules.ORNITHOPTER, function() tryHook() end)
        log('ready: Carriers with a persistence id from ' .. rules.FIRST_ID .. ' on become dropships')
    else
        log('ready: the parts welded onto a Carrier get their Sardaukar look')
    end
    step('torch hook', function() RegisterHook(rules.MODULE_LOOKUP, torchHook) end)
    step('enter hook', function()
        RegisterHook(rules.CAN_ACTIVATE, function() end, function(self)
            local ok, answer = pcall(enterAllowed, self)
            if ok then return answer end
            return nil
        end)
    end)
    LoopInGameThreadWithDelay(1000, function()
        if rules.DRESSING and hookTries < 30 then tryHook() end -- (the construction callback tries again for as long as the game runs)
        step('sweep', function()
            for _, v in ipairs(FindAllOf('DuneVehicle') or {}) do
                if valid(v) then
                    if rules.DRESSING then convert(v, 'sweep') end
                    nativeParts(v)
                end
            end
            local piloted = false
            for _, mine in pairs(natives) do
                if valid(mine.v) and call(function() return mine.v.m_bIsPossessed end) == true then piloted = true end
            end
            if piloted or next(vulture.keys) ~= nil then vultureKeys(piloted) end
            for name, mine in pairs(natives) do
                if not valid(mine.v) then
                    if wing.owner == name then wingRelease() end
                    natives[name] = nil
                end
            end
            for name in pairs(ships) do tick(name) end
            playerReach()
        end)
    end)
end
