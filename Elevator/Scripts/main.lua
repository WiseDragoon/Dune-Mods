-- Elevator: cars that ride shafts, called and ridden through the game's own prompts, plus a teleporter between call
-- consoles that no car serves.
--
-- Pieces (WiseCore pieces, WiseCore/pieces.lua):
--   Elevator Call Console (a small storage container with the console model and no slots): one per floor beside a
--     shaft. Prompt title: the name set in Manage > General Settings, else automatic ("Base" on the platform's floor,
--     "1st Floor", "2nd Floor"... above, "Basement 1"... below). E: Call the elevator; hold F: Manage. In a column
--     with no car: E Up / F Down teleport, and Manage.
--   Elevator Platform 1 Triangle, 2 Triangles and 4 Triangles (1.1; as below, on triangle floors: the car is made of
--     triangle tiles, the platform's triangle its first; floors.triPlaces, placeTriCar).
--   Elevator Platform (variable) (as below, but its car takes the shape of its shaft, up to 60 tiles: squares on a
--     square floor, triangles on a triangle floor, of any shape; one tile where the building shows no shaft. The shape is
--     kept (shapes.txt, Scripts/shapes.lua) until the platform is demolished or moved: planVariable, floors.shaftCells,
--     floors.triShaft).
--   Elevator Platform (1x1), 2x2, 3x3, 3x4, 3x5 and 5x9 (the same small storage container with the console model): on
--     the bottom floor of a shaft. A car of that many floor tiles, snapped to the building grid, appears there: it
--     fills the shaft found in the building around the platform (floors cut above it, or walls, railings or pillars
--     around it at its level), else it is placed by the console (floors.consoleRule). The platform's console and prompt
--     ride with it. Prompt title: "Elevator (<floor>)", then its floors, the top one first,
--     numbered from 1 for the lowest: while the player looks at this console, number keys 1-9 send the car there
--     (and the hotbar's 1-8 are off). E: Up;
--     F: Down; hold E: Change tiles (a window with the build menu's pictures of 17 of the game's floor and rooftop pieces, or of 13 triangle ones on
--     a triangle car, Scripts/styles.lua; kept per elevator in tiles.txt).
--   Retired pieces (0.1-0.3 Elevator Console and Platform, the 0.4.0 chair platforms) still load but are out of the
--   build menu and do nothing.
-- Consoles snap to the nearest of their grid cell's 8 spots (edge middles, corners), turned as built to 45 degrees of
-- the grid; on a triangle floor to the nearest of its triangle's 3 corners, turned to 30 degrees of it. Only the console
-- models (and their prompt boxes) move; the placed pieces stay where they were put, so saves and the construction tool
-- are unaffected.
-- Keys: the game's own (its Interact and F actions), through the prompts (Scripts/prompts.lua), and the number keys
-- 1-9, which act only while the player looks at a car's console.
-- Car tiles: StaticMeshActors we spawn (game mesh, Movable, BlockAll collision), moved every frame while riding; a
-- player standing on them is carried by the engine's based movement. Vehicles on a car (sandbikes, buggies...) are
-- moved with it every frame by the mod (TeleportTo), asleep, awake or driven: their own physics could not follow it.
-- A player the game puts under a rising car's floor (getting out of a vehicle on it) is put back on the car.
-- Never saved by the game: made again from the platforms on every world load, each at the floor where it last stopped
-- (parked.txt, Scripts/parked.lua). Tiles whose platform is gone are hidden and reused, not destroyed (game.lua says
-- why). A car coming to a stop plays the sound of a CHOAM Facility door opening, centred
-- on the stop.
-- Settings: mod.ini, from the launcher, or from the NBS Settings menu (F10), which applies them at once.
-- Cost: one FindAllOf of the pieces' class per second; once per car when it appears, a look at the buildings around it
-- (bigger than 1x1); per frame only while a car moves (about 1 ms more per vehicle on it). No UObject is kept between
-- frames: tiles and vehicles are kept as paths, pieces by address.
local TAG = '[Elevator] '
-- The pieces are WiseCore pieces (WiseCore/pieces.lua): actors of the Small Storage Container's class (shared with the
-- game's containers and other mods' pieces), told apart by their building type (row). Both are written into saves:
-- never change them once pieces are placed.
local PIECE_CLASS = 'BP_SpiceSiloContainer_C'
local CALL_CONSOLE = 'WC_Elevator_CallConsole'
-- The cars: w x l square tiles, w <= l (a long car runs either way round, floors.fit and floors.consoleRule), or tri
-- triangle tiles (1, 2 or 4: floors.triPlaces), or var: the shape of the shaft (planVariable).
local CARS = {
    WC_Elevator_Lift1x1 = { w = 1, l = 1 }, WC_Elevator_Lift2x2 = { w = 2, l = 2 }, WC_Elevator_Lift3x3 = { w = 3, l = 3 },
    WC_Elevator_Lift3x4 = { w = 3, l = 4 }, WC_Elevator_Lift3x5 = { w = 3, l = 5 }, WC_Elevator_Lift5x9 = { w = 5, l = 9 },
    WC_Elevator_Lift1T = { tri = 1 }, WC_Elevator_Lift2T = { tri = 2 }, WC_Elevator_Lift4T = { tri = 4 },
    WC_Elevator_LiftVariable = { var = true },
}
local ROWS = { [CALL_CONSOLE] = true } -- every row the scan looks for
for row in pairs(CARS) do ROWS[row] = true end
local SCAN_MS = 1000
local DEMOLISH_NEAR = 6000 -- cm: a platform that vanishes with the player this close was demolished; farther it only streamed out
-- Heights: a placed piece's pivot is on the walk surface of the floor it stands on (0 to 1 cm over it), so a car
-- stops with its walk surface at the pivot of that floor's call console.
local SIT = 1.4       -- a console model above its piece's pivot
local LIFT = 2.0      -- the car rests this much above its home floor, over that floor's own tile: more than any
                      -- style's trims rise over its walk surface (Observer Floor: 1.85 cm), so none shows through
local CELL_HALF = 256 -- half a building-grid cell
local BUILDING_RANGE = 20000
local FADE_OUT_MS, HOLD_MS, FADE_IN_S = 250, 150, 0.4
local RAIL_S = 0.5    -- the railings rise out of the floor over this long as a ride starts, and sink into it over this long before it ends
local LOOK_S = 0.3    -- the player looks at a console while the game polled its prompt this recently (10+ times a second)
local ASSIST_S = 5    -- after the game's last poll of a console, the crosshair is checked this long for the same console (see assistLook)
local AIM_CM = 1000   -- how far that check looks (it only continues a look the game itself reported)
local HOP_S = 5       -- ... and it can only begin this long after the character was moved for a door setting (the user's report)
local lastHop, hopLogged = -math.huge, true -- when the character was last moved for a door setting (a line is logged about the look after it)
local FLOOR_KEYS = { 'ONE', 'TWO', 'THREE', 'FOUR', 'FIVE', 'SIX', 'SEVEN', 'EIGHT', 'NINE' } -- UE4SS Key names
local ARRIVAL_SOUND = '/Game/Dune/Audio/Events/AAA_NEW/BuildingCrafting/BAC_Building/BAC_Building_Doors/AD_BAC_Choam_Door_Tier2_Open.AD_BAC_Choam_Door_Tier2_Open'

local ROOT = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/Scripts/[^/]+$')
local floors = dofile(ROOT .. '/Scripts/floors.lua')
local game = dofile(ROOT .. '/Scripts/game.lua')
local prompts = dofile(ROOT .. '/Scripts/prompts.lua')
local styles = dofile(ROOT .. '/Scripts/styles.lua')
local parked = dofile(ROOT .. '/Scripts/parked.lua')
local shapes = dofile(ROOT .. '/Scripts/shapes.lua')
local doors = dofile(ROOT .. '/Scripts/doors.lua')
local NBS = dofile(ROOT .. '/Scripts/nbs_settings_client.lua')
local preview = dofile(ROOT .. '/Scripts/preview.lua')
local ghosts = dofile(NativeSharedFolder() .. '/ghost.lua') -- WiseCore's (Scripts/shared/ghost.lua); preview.lua has stopped the load, saying why, when it is missing
local windowLoaded, window = pcall(function() return dofile(NativeSharedFolder() .. '/window.lua') end) -- the window that asks for a car's tiles
if not windowLoaded then
    error('Elevator: WiseCore\'s shared window.lua is not available (' .. tostring(window) .. '): is WiseCore installed and up to date?', 0)
end
local TILES_FILE = ROOT .. '/tiles.txt' -- written by the mod; the launcher keeps it when it updates the mod
local PARKED_FILE = ROOT .. '/parked.txt' -- where each car last stopped: the same
local SHAPES_FILE = ROOT .. '/shapes.txt' -- the shape of each variable platform's car: the same

local function log(text) print(TAG .. text .. '\n') end
local ghost = ghosts.new(log) -- the build preview's ghost of a car (WiseCore's shared ghost.lua)

-- ---- settings (mod.ini, edited in the launcher or the NBS Settings menu) ------------------------------------------
local function readIni(path)
    local values, section = {}, ''
    local f = io.open(path, 'r')
    if not f then return values end
    for line in f:lines() do
        line = line:match('^%s*(.-)%s*$')
        local name = line:match('^%[(.-)%]$')
        if name then
            section = name
        elseif line ~= '' and not line:match('^[;#]') then
            local k, v = line:match('^(.-)%s*=%s*(.-)$')
            if k then values[section .. '.' .. k] = v end
        end
    end
    f:close()
    return values
end

local ini = {}

local function number(key, default, lo, hi) -- whole numbers within [lo, hi]
    local v = tonumber(ini[key])
    if v == nil then return default end
    return math.floor(math.max(lo, math.min(hi, v)))
end

local function flag(key, default)
    local v = ini[key]
    if v == nil then return default end
    v = v:lower()
    return v == 'true' or v == '1' or v == 'yes'
end

-- Every setting is read where it is used, so the NBS Settings menu can change them while the game runs.
local TILES, GAP, SPEED, FADE, DOORS, RAILS
local function loadSettings()
    ini = readIni(ROOT .. '/mod.ini')
    TILES = number('Elevator.ShaftTiles', 1, 1, 9)
    GAP = number('Elevator.FloorGap', 200, 50, 2000)
    SPEED = number('Elevator.Speed', 250, 50, 2000)
    FADE = flag('Elevator.Fade', true)
    DOORS = flag('Elevator.Doors', true)
    RAILS = flag('Elevator.Rails', true)
    floors.CORNER_IN = number('Elevator.CornerInset', 110, 30, 200) -- every corner spot is worked out from it
end
dofile(ROOT .. '/Scripts/settings.lua').start(ROOT, function(cm) return floors.shaftTiles(cm, game.STEP) end, log) -- an update's new settings, and the old Shaft radius in tiles
loadSettings()

local function settingsText()
    return string.format('shaft reach %d tile%s, floor gap %d cm, car speed %d cm/s, corner inset %d cm, fade %s, doors %s, rails %s', TILES,
        TILES == 1 and '' or 's', GAP, SPEED, floors.CORNER_IN, tostring(FADE), DOORS and 'on' or 'off', RAILS and 'on' or 'off')
end

-- The mod's version and author, from mod.json.
local function manifest()
    local f = io.open(ROOT .. '/mod.json', 'r')
    local text = f and f:read('a') or ''
    if f then f:close() end
    return { version = text:match('"version"%s*:%s*"([^"]*)"') or '?', author = text:match('"author"%s*:%s*"([^"]*)"') or '' }
end

-- The floor tiles chosen for each elevator (tiles.txt), and where each car last stopped (parked.txt).
local choices = styles.load(TILES_FILE)
local stopped = parked.load(PARKED_FILE)
local savedShapes = shapes.load(SHAPES_FILE, floors.VARIABLE_MAX)

-- ---- state (per world) -------------------------------------------------------------------------------------------
-- car = { key = platform address, w, l (its size: CARS; a car of triangles has tri, its count, instead, shape =
--         'triangle' and tris = its triangles { x, y, yaw }, base = the triangle its platform stands on; a variable car
--         has var = true, no size, and either tris (shape 'triangle') or cells = its tiles' middles { x, y } (shape
--         'square')), tiles = {
--         paths }, style (tile style id), x, y (block middle),
--         yaw (its grid's), hx, hy (half its size along its grid's X and Y; a triangle car's: the same
--         half-diagonal each, a circle around it), z (walk surface now), home (walk surface
--         at the platform's floor), frame (the building grid or nil), cell (the middle of the console's cell),
--         mount = { dx, dy, yaw } (the console's spot on the car), anchor = { x, y, z, yaw } (the platform as
--         placed), moving }
-- consoles = call consoles as stops: { key, x, y (snapped spot), z (piece pivot), yaw, custom (Manage name or '') },
--            refreshed each scan
local state = { world = nil, cars = {}, tiles = {}, rails = {}, railMesh = {}, frames = {}, consoles = {}, epoch = 0 } -- epoch: counts the cars built, moved and gone
local shaftDoors = {} -- the shaft's doors and hatches (filled in below, after carNear)

-- What the build preview reads of the building around a spot (the floors above, the shaft's pieces): it asks at every new spot,
-- and a read costs 11 to 39 ms (game.floorsAbove 11 to 39, shaftPieces about 19; measured 2026-12-09 on the user's base). One
-- read covers an area 20 m wider than asked and 3 m higher and lower, and is kept 4 seconds (a floor built above meanwhile
-- shows in the ghost after that; the scan always reads fresh). The crosshair moves over a console's top and sides, so the spot's
-- height changes from frame to frame: the list is filtered by the asked spot's own height, giving what a fresh read there
-- would. It stands in for `game` in planCar.
local previewRead = {}
do
    local TTL, MARGIN, Z_MARGIN = 4, 2000, 300 -- seconds, cm around the first spot, cm of height around it
    local c, shaft = nil, nil
    function previewRead.drop() c, shaft = nil, nil end
    -- game.shaftInstances: the raw list of the area, read once
    function previewRead.shaftInstances(p, radius, range)
        local covered = shaft and shaft.range == range and shaft.radius >= radius and os.clock() - shaft.at < TTL
            and math.abs(p.z - shaft.z) <= Z_MARGIN and (p.x - shaft.x) ^ 2 + (p.y - shaft.y) ^ 2 <= (shaft.radius - radius) ^ 2
        if not covered then
            shaft = { x = p.x, y = p.y, z = p.z, radius = radius + MARGIN, range = range, at = os.clock() }
            -- (a variable platform asks for game.LEVEL_MARGIN more, down to the floor it stands on, from any height within Z_MARGIN)
            shaft.list = game.shaftInstances(p, shaft.radius, range, game.LEVEL_MARGIN + Z_MARGIN)
        end
        return shaft.list
    end
    -- the pieces around cell (ci, cj) of frame, as game.shaftPieces
    function previewRead.shaftPieces(frame, p, ci, cj, reach, range)
        return game.shaftPick(previewRead.shaftInstances(p, game.shaftRadius(reach), range), frame, p, ci, cj, reach)
    end
    function previewRead.floorsAbove(p, reach, range)
        local covered = c and c.range == range and c.reach >= reach and os.clock() - c.at < TTL and math.abs(p.z - c.z) <= Z_MARGIN
            and (p.x - c.x) ^ 2 + (p.y - c.y) ^ 2 <= (c.reach - reach) ^ 2
        if not covered then
            c = { x = p.x, y = p.y, z = p.z, reach = reach + MARGIN, range = range, at = os.clock() }
            c.list = game.floorsAbove(p, c.reach, range, Z_MARGIN)
        end
        local out = {}
        for _, e in ipairs(c.list) do
            local dz = e.z - p.z
            if dz > game.ABOVE_FROM and dz <= game.ABOVE_TO and (e.x - p.x) ^ 2 + (e.y - p.y) ^ 2 <= reach * reach then out[#out + 1] = e end
        end
        return out
    end
end

-- A new world (or a fresh start in one): forget the old world without touching it, take back left-over tiles.
local function reset(world)
    state.world, state.cars, state.frames, state.consoles = world, {}, {}, {}
    state.epoch = state.epoch + 1
    shaftDoors.reset()
    previewRead.drop()
    ghost.forget()
    game.forgetGrids()
    state.tiles = game.leftovers(styles.meshNames())
    if #state.tiles > 0 then log('took back ' .. #state.tiles .. ' hidden car tile(s) left in this world') end
    state.rails, state.railMesh = game.leftovers(styles.railNames()), {}
    if #state.rails > 0 then log('took back ' .. #state.rails .. ' hidden railing(s) left in this world') end
end

-- The building grid a piece stands on ({ x, y, yaw }: through the middle of the tiles; game.grid), found once per
-- piece. ignore: actors the look down goes through (the piece, a new car's tiles stacked on it).
local function gridFrame(piece, ctx, ignore)
    local g, sure = game.grid(piece, ctx, ignore or { ctx }, BUILDING_RANGE)
    return g and { x = g.x, y = g.y, yaw = g.yaw, sure = sure, tri = g.tri } or nil
end
local function frameFor(piece, ignore)
    local f = state.frames[piece.key]
    if f == nil then
        f = gridFrame(piece, piece.actor, ignore) or false
        state.frames[piece.key] = f
    end
    return f or nil
end

-- How far beside a car's edge (any size or shape) its call consoles, doors and hatches may stand: the Shaft reach setting, in tiles.
local function reach() return floors.shaftReach(TILES, game.STEP) end
local function beside(car, p)
    if car.pieces then return floors.piecesDistance(car.pieces, p, game.STEP) end
    if car.tris then return floors.trisDistance(car.tris, p, game.STEP) end
    if car.cells then return floors.cellsDistance(car.cells, p, car.yaw, CELL_HALF) end
    return floors.rectDistance(p, car, car.yaw, car.hx, car.hy)
end
local function onCar(car, p) return beside(car, p) == 0 end

-- The car whose shaft a stop (a call console) is in: the nearest within reach.
local function carNear(s)
    local best, bestD = nil, math.huge
    for _, car in pairs(state.cars) do
        local d = beside(car, s)
        if d <= reach() and d < bestD then best, bestD = car, d end
    end
    return best
end

-- ---- the shaft's doors and hatches (doors.lua; Elevator/research/DOORS_DESIGN.md) ------------------------------------------
-- A car that leaves a floor shuts that floor's doors and hatches in its shaft (within the shaft reach of its edge; hatches inside it),
-- and a car about to stop at a floor opens that floor's, by the game's own hand press (game.lua), which needs WiseCore's native helper
-- (without it one line is logged and the doors stay as the game has them). Doors are worked ONLY around a ride: moveCar's ride is the
-- window for the presses (asked again every half second in it), and a short tail after the stop sends the doors' "close automatically"
-- settings. A parked car touches no door. Each entry point is guarded: an error in here must never stop a car.
-- The game takes that setting only with the character within about 10 m of the door, so game.lua moves the character next to a farther
-- door for the call and back (G.hop). That is safe only with the character standing on something at rest and no key held: at the start
-- of a ride (key still down, car about to move) and during it, it left riders falling, jumping, or with the hotbar slot of the floor key
-- equipped (the user's reports 2026-12-13). So only the tail hops, in its first pass, 0.6 s after the stop (the key is normally up by
-- then: a timing bet). The tail changes settings of doors of a PARKED car, nothing else (no press): the settings cannot be sent in the ride.
do
    local DOORS_FILE = ROOT .. '/doors.txt' -- the doors whose "close automatically" the mod switched off (they get it back when their car leaves)
    local STEP_EVERY = 0.5  -- s between two passes over the doors of a ride
    local TAIL_AFTER = 0.6  -- s after the car stops: the floor key is up and the rider has landed
    local TAIL_PASSES = 6   -- passes of the tail, STEP_EVERY apart: the game takes a setting within about 1.5 s of the call
    shaftDoors.LEAD = 2.5   -- s: the doors are asked this long before the car stops, so they are open when it does
    local broken, lastError, lastStep = nil, nil, 0
    local tailRun = 0 -- the tail being run (a new ride or a new world ends it: the next tail does what is left)
    local D = doors.new({
        check = game.doorCheck, state = game.doorState, press = game.doorPress, locate = game.doorAt,
        autoClose = function(path, value, hop)
            local sent, hopped, note = game.doorAutoClose(path, value, hop == true)
            if hopped then lastHop, hopLogged = os.clock(), false end
            return sent, hopped, note
        end,
        store = function(list) return doors.save(DOORS_FILE, list) end,
        fault = function(why)
            if not broken then
                broken = why
                log('doors: ' .. why .. ' (the shaft doors stay as the game has them)')
            end
        end,
        log = function(text) log('doors: ' .. text) end,
    })
    D.load(doors.load(DOORS_FILE))

    local function guarded(name, f, ...)
        local ok, err = pcall(f, ...)
        if not ok and err ~= lastError then
            lastError = err
            log('doors error (' .. name .. '): ' .. tostring(err))
        end
    end
    local function step()
        lastStep = os.clock()
        if not broken then D.step() end
    end
    local function short(class) return (class:gsub('^BP_', ''):gsub('_C$', '')) end
    local function anyMoving()
        for _, c in pairs(state.cars) do if c.moving then return true end end
        return false
    end
    -- The doors of car's stop at height z, wished open or closed, and a first pass over them.
    local function wish(car, z, want)
        if broken or not DOORS then return end
        local cars = {}
        for _, c in pairs(state.cars) do cars[#cars + 1] = c end
        local list = doors.pick(game.doors(z, doors.Z_TOL), car, z, { cars = cars, beside = beside, reach = reach() })
        if #list == 0 then return end
        local parts = {}
        for _, d in ipairs(list) do parts[#parts + 1] = string.format('%s %.0f cm', short(d.class), beside(car, d)) end
        log(string.format('doors: %s %d at height %.0f (%s from the car)', want == 'open' and 'opening' or 'closing', #list, z, table.concat(parts, ', ')))
        D.wish(list, want, car)
        step()
    end

    -- The car leaves height z: its doors there are shut. A ride that starts ends the tail of the one before.
    function shaftDoors.leave(car, z)
        tailRun = tailRun + 1
        guarded('leave', wish, car, z, 'closed')
        -- The settings of the doors being left that the mod had switched off go back now, from where the character stands (on the car, next
        -- to them: within the game's 10 m, so no hop): nobody is moved, and the later tail finds nothing to send for them.
        guarded('leaveSettle', D.settle, false, car)
    end
    -- The car stops at z (in shaftDoors.LEAD seconds): its doors there open.
    function shaftDoors.arrive(car, z) guarded('arrive', wish, car, z, 'open') end
    -- Every frame of a ride: the doors still to press are asked again, twice a second.
    function shaftDoors.tick()
        if D.pending() == 0 or os.clock() - lastStep < STEP_EVERY then return end
        guarded('step', step)
    end

    -- The tail: 0.6 s after the stop, then every half second, the settings still to send (the first pass may move the character next to a
    -- far door). It ends when nothing is left, when a car moves again, after TAIL_PASSES passes (one line for each setting that did not
    -- change), or with the world.
    local function tail()
        local run, pass = tailRun, 0
        local function go()
            if run ~= tailRun or broken or not DOORS or anyMoving() then return end
            pass = pass + 1
            guarded('tail', D.settle, pass == 1)
            if D.settlePending() == 0 then return end
            if pass >= TAIL_PASSES then return guarded('giveUp', D.giveUp) end
            ExecuteInGameThreadWithDelay(math.floor(STEP_EVERY * 1000), go)
        end
        ExecuteInGameThreadWithDelay(math.floor(TAIL_AFTER * 1000), go)
    end

    -- The ride is over (the car stopped, or its platform went): a last pass, its presses end, and the tail starts.
    function shaftDoors.finish(car)
        guarded('finish', function()
            if D.pending() > 0 then step() end
            D.release(car)
            if not DOORS then D.letGo(false) return end -- switched off during the ride: from where the character stands (no hop: the car has just stopped)
            if D.settlePending() > 0 then tail() end
            ExecuteInGameThreadWithDelay(12000, function() if DOORS then guarded('audit', D.audit) end end)
        end)
    end
    function shaftDoors.reset() tailRun = tailRun + 1 D.reset() end
    -- A setting changed: with the doors switched off, every door whose setting the mod switched off gets it back (a car that moves keeps
    -- the character still: it waits for the car to stop, finish does it).
    function shaftDoors.settings()
        if DOORS or anyMoving() then return end
        guarded('letGo', D.letGo, true)
    end
end

-- ---- floors and names ------------------------------------------------------------------------------------------
-- The floors a car stops at: the call consoles in its shaft and its own platform's floor (marked home).
local function carLevels(car)
    local stops = { { x = car.anchor.x, y = car.anchor.y, z = car.anchor.z, yaw = car.anchor.yaw, home = true } }
    for _, c in ipairs(state.consoles) do
        if beside(car, c) <= reach() then stops[#stops + 1] = c end
    end
    return floors.column(stops, car, math.huge, GAP)
end

local function homeIndex(levels)
    for i, f in ipairs(levels) do
        for _, s in ipairs(f.stops) do
            if s.home then return i end
        end
    end
    return nil
end

-- A floor's name: the name a console on it was given in Manage, else the automatic one.
local function levelName(f, i, home)
    for _, s in ipairs(f.stops) do
        if s.custom and s.custom ~= '' then return s.custom end
    end
    return floors.floorName(i, home)
end

-- The car's walk surface when it stands at floor f: flush with that floor, or resting on its home floor.
local function levelZ(car, f)
    for _, s in ipairs(f.stops) do
        if s.home then return car.home end
    end
    return f.z
end

-- ---- cars ------------------------------------------------------------------------------------------------------
-- Where the platform's console stands on the car right now.
local function consoleSpot(car) return { x = car.x + car.mount.dx, y = car.y + car.mount.dy, z = car.z + SIT } end

-- The style of one of the car's tiles: its style, or for a triangle of a car of squares and triangles the partner's.
local function styleOf(car, triangle) return styles.tile(styles.get(car.style, car.shape), car.shape, triangle) end

-- The pivot height of a tile (a triangle of a mixed car, or not): its style's walk surface at car.z. The first tile's is where
-- the car's height is set; the others ride on it, each at its own surface (the pairs' differ by up to 2 cm).
local function tileZ(car, triangle) return car.z - styleOf(car, triangle).surface end

-- The platform's console model stands on the car at its spot, and its prompt box follows the model. Both stay in the
-- platform's own actor: attached to a tile (another actor), the game no longer offered the prompt (0.4.0). While the
-- car rides, moveCar moves the model every frame (by its path, kept in car.model).
local function mountConsole(car, actor)
    local model = game.model(actor)
    if not model then return end
    car.model = game.pathOf(model)
    game.placeModel(model, consoleSpot(car), car.mount.yaw)
    game.fitConsole(actor, model, 'car') -- its buttons (up, down) and collision ride along: they hang off the model
    local prompt = game.prompt(actor)
    if prompt then game.followModel(prompt, model) end
    game.hideDecals(actor)
end

-- The console's spot on a placed car, worked out again (a setting changed) in its cell: the car stays where it is, and
-- the next scan moves its console there.
local function remount(car)
    local spot = car.base and floors.triMount(car.anchor, car.base, game.STEP) or floors.mount(car.anchor, car.cell, car.yaw, CELL_HALF)
    car.mount.dx, car.mount.dy = spot.x - car.x, spot.y - car.y
end

-- ---- railings round a moving car (Elevator.Rails) -------------------------------------------------------------------
-- A railing stands on every side of the car's tiles that no other tile touches (floors.railSpots), of the set the tile's style belongs
-- to (styles.RAILS), with its outside face away from the car, and is shown only while the car moves. They are made when the car is laid
-- (hidden, attached to its first tile, so a ride only shows them); a car with fewer sides than it had gives its spare ones back to
-- state.rails, with the hidden ones. state.railMesh remembers the mesh each shows (a railing taken back from the world has none noted).
local function railPieces(car) -- the car's tiles as floors.railSpots reads them
    local list = {}
    for i, s in ipairs(car.spots) do list[i] = { x = s.x, y = s.y, yaw = s.yaw, tri = car.shape == 'triangle' or s.tri } end
    return list
end

local function giveBackRails(car, keep)
    while #car.rails > keep do
        local r = table.remove(car.rails)
        game.detachTile(r)
        game.showPart(r, false)
        state.rails[#state.rails + 1] = r
    end
end

-- Lays the car's railings hidden where its tiles' sides are (the tiles laid first: layTiles). With the setting off the car has none.
-- car.railed: its railings are all laid for its tiles as they are, so a ride has nothing to make.
local function layRails(car)
    car.railed = false
    if not RAILS then return giveBackRails(car, 0) end
    local spots = floors.railSpots(railPieces(car), game.STEP)
    car.railSpot = {} -- [i] = { x, y, tri, height } where railing i stands: what railPose needs to lift it
    giveBackRails(car, #spots)
    local _, pawn = game.player()
    local made = 0
    for i, s in ipairs(spots) do
        local tri = car.spots[s.piece].tri
        local style = styleOf(car, tri)
        local mesh = styles.railMesh(style)
        local reach = styles.railReach(style)
        -- it stands on its tile: its outer face on the edge, not half out of it (a shaft's walls would hide it)
        local at = { x = s.x - s.nx * reach.y, y = s.y - s.ny * reach.y, z = tileZ(car, tri) }
        car.railSpot[i] = { x = at.x, y = at.y, tri = tri, height = reach.z }
        local r = car.rails[i]
        if r == nil then
            r = table.remove(state.rails)
            if r == nil and pawn then
                r = game.spawnRail(pawn, mesh, at, s.yaw)
                if r then
                    state.railMesh[r] = mesh
                    made = made + 1
                end
            end
            if r == nil then break end -- one cannot be made yet: the ride tries again
            car.rails[i] = r
        end
        if state.railMesh[r] ~= mesh and game.setPartMesh(r, mesh) then state.railMesh[r] = mesh end
        game.detachTile(r)
        game.placePart(r, at, s.yaw)
        game.showPart(r, false)
    end
    for _, r in ipairs(car.rails) do game.attachTile(r, car.tiles[1]) end
    car.railed = #car.rails == #spots
    log(string.format('railings: %d of %d laid%s', #car.rails, #spots, made > 0 and (', ' .. made .. ' of them new') or ''))
end

-- Puts the found railings (game.findParts of car.rails) rise e of the way up (0 to 1) at the car's height car.z: at 0 the top of
-- each is level with the car's floor, so it is out of sight under it; at 1 it stands where layRails put it.
local function railPose(car, found, e)
    for i, a in ipairs(found) do
        local s = car.railSpot[i]
        if s then
            local rest = tileZ(car, s.tri)
            game.movePart(a, { x = s.x, y = s.y, z = rest - (s.height - styleOf(car, s.tri).surface) * (1 - e) })
        end
    end
end

-- The car's railings shown (it starts: made first when it lacks some, sunk out of sight, and the found ones returned for the ride
-- to raise) or hidden (it stops, or goes away).
local function showRails(car, on)
    if on and RAILS and not car.railed then layRails(car) end
    if on and not RAILS then giveBackRails(car, 0) end
    local found = on and game.findParts(car.rails) or {}
    railPose(car, found, 0)
    for _, r in ipairs(car.rails) do game.showPart(r, on) end
    return found
end

-- Puts the car's tiles on `spots` ({ x, y, yaw, tri } each: tile i on spot i, tri for a triangle of a mixed car), shown, in the
-- car's style; the first is the one that moves (the others ride on it). Returns the style. The spots are kept: hold E lays
-- the tiles again, each with its own mesh and surface.
local function layTiles(car, spots)
    car.spots = spots
    car.firstX, car.firstY, car.firstTri = spots[1].x, spots[1].y, spots[1].tri
    for i, t in ipairs(car.tiles) do
        game.detachTile(t) -- a reused tile may still hang off another (left by an earlier start of the mod), even the first
        game.setPartMesh(t, styleOf(car, spots[i].tri).mesh) -- a reused tile may show another style
        game.placePart(t, { x = spots[i].x, y = spots[i].y, z = tileZ(car, spots[i].tri) }, spots[i].yaw)
        game.showPart(t, true)
    end
    for i = 2, #car.tiles do game.attachTile(car.tiles[i], car.tiles[1]) end
    layRails(car)
    return styles.get(car.style, car.shape)
end

local function moved(a, b)
    return math.abs(a.x - b.x) > 1 or math.abs(a.y - b.y) > 1 or math.abs(a.z - b.z) > 1 or math.abs(a.yaw - b.yaw) > 0.5
end

-- The triangle a triangle platform at p (turned to yaw) stands on: the triangle floor under it (f.tri), else, with none
-- (a square floor, or no building), a triangle on the platform's cell with its apex pointing the way the console
-- faces. The build preview uses it too.
local function triBase(p, yaw, f)
    if f and f.tri then return f.tri end
    local frame = f or { x = p.x, y = p.y, yaw = yaw }
    local ci, cj = floors.cellOf(p, frame, game.STEP)
    local cell = floors.gridPoint(ci, cj, frame, game.STEP)
    return { x = cell.x, y = cell.y, yaw = (floors.roundYawTo(yaw, frame.yaw, 30) + 180) % 360 }
end

-- A variable platform's car: the shape of its shaft, or one tile where the building shows none. The pieces round the platform are
-- read once (read.shaftInstances), and then:
-- - a base of squares and triangles: the pieces at the platform's level joined side to side, the ones with no floor above them
--   (floors.mixedShaft); used when that holds both kinds, so a shaft of one kind goes by its lattice as before;
-- - else the floor under the platform sets the lattice: a triangle floor, triangles (floors.triShaft: the opening cut in the floors
--   above, no walls), else squares (floors.shaftCells: an opening in the floors above, or a frame at the platform's level,
--   whatever its shape).
-- With `saved` (the shape kept for this platform, shapes.lua) that shape is used as it is: a shaft taken apart or built after the car,
-- or not found yet as the world streams in, changes nothing. Answers like planCar, with `kind` ('square', 'triangle' or 'mixed') and,
-- for squares, `cells` (the tiles' middles { x, y }, turned by `yaw`), for both kinds `pieces` (every tile, with its own yaw and
-- tri). A square car's frame is the building grid, or one through its first tile (a saved shape reads no building); its tiles
-- are the first tile's grid, as a fixed car's.
local function planVariable(piece, f, read, saved)
    local kind, tiles, how, where
    local list = not saved and f and read.shaftInstances(piece, game.shaftRadius(floors.VARIABLE_MAX), BUILDING_RANGE, game.LEVEL_MARGIN)
    local mixed = nil
    local around = list and game.levelAround(list, piece, f)
    if around then
        local found = floors.mixedShaft(around.start, around.level, game.over(list, piece, (floors.VARIABLE_MAX + 1) * game.STEP),
            around.walls, around.posts, game.STEP, floors.VARIABLE_MAX)
        local squares, triangles = 0, 0
        for _, t in ipairs(found or {}) do
            if t.tri then triangles = triangles + 1 else squares = squares + 1 end
        end
        if squares > 0 and triangles > 0 then mixed = found end
    end
    if saved then
        kind, tiles = saved.kind, saved.tiles
        how, where = 'keeps the shape it was built with', 'from its saved shape'
    elseif mixed then
        kind, tiles, how, where = 'mixed', mixed, 'fits its shaft', 'on its squares and triangles'
    elseif f and f.tri then
        kind, where = 'triangle', 'on its triangle floor'
        local found, why = floors.triShaft(f.tri, game.over(list, piece, math.ceil((floors.VARIABLE_MAX + 1) * game.STEP / math.sqrt(3))), game.STEP, floors.VARIABLE_MAX)
        tiles = found or { f.tri }
        how = found and 'fits its shaft' or ('no shaft found: ' .. why)
    else
        kind = 'square'
        local frame = f or { x = piece.x, y = piece.y, yaw = piece.yaw }
        local ci, cj = floors.cellOf(piece, frame, game.STEP)
        local cells, why = nil, 'no building nearby'
        if f then
            cells, why = floors.shaftCells(ci, cj, game.shaftPick(list, frame, piece, ci, cj, floors.VARIABLE_MAX), floors.VARIABLE_MAX)
        end
        tiles = {}
        for i, c in ipairs(cells or { { i = ci, j = cj } }) do
            local m = floors.gridPoint(c.i, c.j, frame, game.STEP)
            tiles[i] = { x = m.x, y = m.y, yaw = frame.yaw }
        end
        how = cells and 'fits its shaft' or ('no shaft found: ' .. why)
        where = f and (f.sure and 'on the building grid' or 'on the nearest building\'s grid (no floor found under the platform)')
            or 'not on a grid (no building nearby)'
    end
    local spots = {}
    for i, t in ipairs(tiles) do spots[i] = { x = t.x, y = t.y, yaw = t.yaw, tri = t.tri } end
    local first = spots[1]
    if kind == 'triangle' or kind == 'mixed' then
        local x, y = 0, 0
        for _, t in ipairs(spots) do x, y = x + t.x, y + t.y end
        x, y = x / #spots, y / #spots
        if kind == 'triangle' then
            local spot = floors.triConsoleSpot(piece, piece.yaw, first, game.STEP)
            local hx = floors.triRadius(spots, x, y, game.STEP) / math.sqrt(2)
            return { kind = kind, frame = f, yaw = first.yaw, x = x, y = y, tris = spots, base = first, hx = hx, hy = hx, -- a circle around the car (the pentashield test)
                mount = { dx = spot.x - x, dy = spot.y - y, yaw = spot.yaw }, spots = spots, how = how, where = where }
        end
        -- squares and triangles: the console stands on the platform's own piece, a triangle's spot or a square's
        local spot, yaw
        if first.tri then
            spot = floors.triConsoleSpot(piece, piece.yaw, first, game.STEP)
            yaw = spot.yaw
        else
            spot = floors.mount(piece, first, first.yaw, CELL_HALF)
            yaw = (f or saved) and floors.roundYaw(piece.yaw, first.yaw) or piece.yaw
        end
        local hx = floors.radius(spots, x, y, game.STEP) / math.sqrt(2)
        return { kind = kind, frame = f or { x = first.x, y = first.y, yaw = first.yaw }, yaw = first.yaw, x = x, y = y, pieces = spots,
            base = first.tri and first or nil, cell = not first.tri and { x = first.x, y = first.y } or nil, hx = hx, hy = hx, -- a circle around the car
            mount = { dx = spot.x - x, dy = spot.y - y, yaw = yaw }, spots = spots, how = how, where = where }
    end
    local origin = { x = first.x, y = first.y, yaw = first.yaw } -- the first tile's grid: the same cells as the building's
    local i0, i1, j0, j1 = math.huge, -math.huge, math.huge, -math.huge
    local cells = {}
    for i, t in ipairs(spots) do
        local ti, tj = floors.cellOf(t, origin, game.STEP)
        i0, i1, j0, j1 = math.min(i0, ti), math.max(i1, ti), math.min(j0, tj), math.max(j1, tj)
        cells[i] = { x = t.x, y = t.y }
    end
    local center = floors.gridPoint((i0 + i1) / 2, (j0 + j1) / 2, origin, game.STEP)
    local spot = floors.mount(piece, first, first.yaw, CELL_HALF)
    return { kind = kind, frame = f or (saved and origin), yaw = first.yaw, x = center.x, y = center.y, cell = { x = first.x, y = first.y },
        cells = cells, hx = (i1 - i0 + 1) * CELL_HALF, hy = (j1 - j0 + 1) * CELL_HALF,
        mount = { dx = spot.x - center.x, dy = spot.y - center.y, yaw = (f or saved) and floors.roundYaw(piece.yaw, first.yaw) or piece.yaw },
        spots = spots, how = how, where = where }
end

-- Where a platform's car would go, worked out and nothing done: the tiles it stands on, and what the scan keeps of the
-- decision. The scan (placeCar) and the build preview (which shows the car before the platform is built) both use it, so
-- they cannot disagree. size: a CARS entry; piece: the platform, { x, y, z, yaw }; f: the grid under it (game.grid:
-- { x, y, yaw, sure, tri }) or nil; read: where the building's pieces are read from (default game: shaftPieces and
-- floorsAbove), so the preview can give it a cache. saved: a variable platform's kept shape (shapes.lua), nil for the preview.
-- Returns { frame, yaw, x, y, cell, tris, base, hx, hy, mount, spots =
-- { { x, y, yaw } per tile, the first being the platform's }, where, how } (where, how: words for the log), and for a variable
-- car kind and cells (planVariable).
--
-- A triangle platform: its triangle is the car's first. The console stands at that triangle's corner nearest to the
-- platform (3 spots: no edge middles), turned to 30 degrees. A car of 2 or 4 triangles fills the opening cut in the floors
-- above, when they show one (floors.triOpen), else grows away from the console's corner whichever way the console faces
-- (floors.triAway: the corner is the car's corner).
--
-- A square platform: the console stands at its cell's spot nearest to the platform, facing as built; the car fills the
-- shaft the building shows around it (floors.fit; a 1x1 car is its cell), else it goes by the console
-- (floors.consoleRule). A platform off any building is its own grid.
local function planCar(size, piece, f, read, saved)
    read = read or game
    if size.var then return planVariable(piece, f, read, saved) end
    if size.tri then
        local base = triBase(piece, piece.yaw, f)
        local spot, spotIndex = floors.triConsoleSpot(piece, piece.yaw, base, game.STEP)
        local places, how = floors.triPlaces(base, size.tri, game.STEP), nil
        if size.tri > 1 then
            local open = f and f.tri and floors.triOpen(places, read.floorsAbove(piece, 4 * game.STEP, BUILDING_RANGE), game.STEP)
            if open then
                places, how = open, 'fits its shaft'
            else
                how = (f and f.tri) and 'grows away from its console\'s corner (no shaft found)' or 'grows away from its console\'s corner (no triangle floor under it)'
            end
        end
        local place = floors.triAway(places, spotIndex)
        local spots = {}
        for i, t in ipairs(place.tris) do spots[i] = { x = t.x, y = t.y, yaw = t.yaw } end
        local hx = floors.triRadius(place.tris, place.x, place.y, game.STEP) / math.sqrt(2)
        return { frame = f, yaw = base.yaw, x = place.x, y = place.y, tris = place.tris, base = base,
            hx = hx, hy = hx, -- a circle around the car (the pentashield test)
            mount = { dx = spot.x - place.x, dy = spot.y - place.y, yaw = spot.yaw }, spots = spots, how = how,
            where = (f and f.tri) and 'on its triangle floor' or 'not on a triangle floor' }
    end
    local frame = f or { x = piece.x, y = piece.y, yaw = piece.yaw }
    local ci, cj = floors.cellOf(piece, frame, game.STEP)
    local cell = floors.gridPoint(ci, cj, frame, game.STEP)
    local spot, at = floors.mount(piece, cell, frame.yaw, CELL_HALF)
    local block, how = nil, nil
    if f and size.w * size.l > 1 then
        local around = read.shaftPieces(frame, piece, ci, cj, size.l + 1, BUILDING_RANGE)
        block = floors.fit(floors.places(ci, cj, size.w, size.l), around)
        how = block and 'fits its shaft'
    end
    if not block then
        block = floors.consoleRule(ci, cj, size.w, size.l, at, floors.facing(piece.yaw, frame.yaw))
        how = size.w * size.l > 1 and 'placed by its console (no shaft found)' or nil
    end
    local center = floors.blockMiddle(block, frame, game.STEP)
    local spots = {}
    for i, t in ipairs(floors.tiles(block, frame, game.STEP)) do spots[i] = { x = t.x, y = t.y, yaw = frame.yaw } end
    return { frame = f, yaw = frame.yaw, x = center.x, y = center.y, cell = cell,
        hx = block.a * CELL_HALF, hy = block.b * CELL_HALF,
        mount = { dx = spot.x - center.x, dy = spot.y - center.y, yaw = f and floors.roundYaw(piece.yaw, f.yaw) or piece.yaw },
        spots = spots, how = how,
        where = f and (f.sure and 'on the building grid' or 'on the nearest building\'s grid (no floor found under the platform)')
            or 'not on a grid (no building nearby)' }
end

-- The car has n tiles (a variable car's shape says how many): more come from the hidden ones or are made, fewer are hidden and
-- kept for later. False when one cannot be made yet.
local function fitTiles(car, n, pawn, piece)
    while #car.tiles > n do
        local t = table.remove(car.tiles)
        game.detachTile(t)
        game.showPart(t, false)
        state.tiles[#state.tiles + 1] = t
    end
    local style = styles.get(car.style, car.shape)
    while #car.tiles < n do
        local t = table.remove(state.tiles) or game.spawnPart(pawn, style.mesh, piece, piece.yaw)
        if t == nil then return false end
        car.tiles[#car.tiles + 1] = t
    end
    return true
end

local function saveShapes()
    local saved, err = shapes.save(SHAPES_FILE, savedShapes)
    if not saved then log('shapes.txt not saved: ' .. tostring(err)) end
end

-- Puts a car where its platform's plan says (planCar), tiles and console, and logs it. A variable car keeps the shape it was
-- built with (shapes.txt): it is worked out from the shaft only for a platform with no shape kept, and again for a platform that
-- was moved (the shape it had stays behind with the platform; one put down where it was, or a Move cancelled, keeps it).
-- False when a tile cannot be made yet (nothing is kept then: the next scan tries again).
local function placeCar(car, piece, pawn)
    car.restore = nil -- a car placed again starts at its platform
    car.hidden = nil
    local saved = nil
    if car.var then
        if car.anchor and moved(car.anchor, piece) then
            if shapes.forget(savedShapes, car.anchor) then saveShapes() end
            state.frames[piece.key] = nil -- the grid under it is the new place's
        end
        saved = shapes.find(savedShapes, piece)
    end
    local ignore = { piece.actor } -- and the car's own tiles: new ones are spawned stacked on the platform
    for _, t in ipairs(car.tiles) do
        local a = game.find(t)
        if a then ignore[#ignore + 1] = a end
    end
    local plan = planCar(car, piece, not saved and frameFor(piece, ignore) or nil, game, saved)
    if car.var then
        car.shape = plan.kind
        car.style = styles.get(styles.find(choices, piece), car.shape).id
    end
    if not fitTiles(car, #plan.spots, pawn, piece) then return false end
    car.frame, car.yaw, car.x, car.y, car.cell = plan.frame, plan.yaw, plan.x, plan.y, plan.cell
    car.tris, car.base, car.cells, car.pieces = plan.tris, plan.base, plan.cells, plan.pieces
    car.hx, car.hy = plan.hx, plan.hy
    car.home = piece.z + LIFT
    car.z = car.home
    car.anchor = { x = piece.x, y = piece.y, z = piece.z, yaw = piece.yaw }
    car.mount = plan.mount
    local style = layTiles(car, plan.spots)
    mountConsole(car, piece.actor)
    if car.var and not saved then
        shapes.remember(savedShapes, piece, plan.kind, plan.spots)
        saveShapes()
    end
    state.epoch = state.epoch + 1
    log(string.format('%s car at %.0f %.0f %.0f, %s tiles, %s%s',
        car.var and (#car.tiles .. '-tile variable') or car.tri and (car.tri .. '-triangle') or (car.w .. 'x' .. car.l),
        car.x, car.y, car.z, styles.label(style, car.shape), plan.where, plan.how and (', ' .. plan.how) or ''))
    return true
end

-- A car for a new platform, from hidden tiles or new ones; nil (tried again next scan) if a tile cannot be made yet.
-- Its tiles are the style chosen for this platform before (tiles.txt), else the default of its shape (Observer Floor,
-- Duneman Triangle Floor). A variable car starts with its first tile: placeCar adds the rest once the shaft is known.
local function newCar(key, pawn, piece, size)
    local shape = size.tri and 'triangle' or 'square'
    local style = styles.get(styles.find(choices, piece), shape)
    local tiles = {}
    for i = 1, size.var and 1 or size.tri or size.w * size.l do
        tiles[i] = table.remove(state.tiles) or game.spawnPart(pawn, style.mesh, piece, piece.yaw)
        if tiles[i] == nil then
            for j = 1, i - 1 do state.tiles[#state.tiles + 1] = tiles[j] end
            return nil
        end
    end
    local car = { key = key, w = size.w, l = size.l, tri = size.tri, var = size.var, shape = shape, tiles = tiles, rails = {}, moving = false, style = style.id }
    if not placeCar(car, piece, pawn) then
        for _, t in ipairs(car.tiles) do
            game.showPart(t, false)
            state.tiles[#state.tiles + 1] = t
        end
        return nil
    end
    local height = parked.find(stopped, piece)
    if height and math.abs(height - car.home) >= 1 then car.restore, car.restoreScans = height, 0 end -- see restore
    return car
end

-- A car's tiles become the style `id`. The walk surface stays where it is, so nothing standing on the car moves; only the
-- tiles' pivot does. The choice is saved at once.
local function restyle(car, id)
    if car.moving then return end
    local style = styles.get(id, car.shape)
    car.style = style.id
    layTiles(car, car.spots)
    styles.remember(choices, car.anchor, style.id)
    local saved, err = styles.save(TILES_FILE, choices)
    log('tiles: ' .. styles.label(style, car.shape) .. (saved and '' or ' (not saved: ' .. tostring(err) .. ')'))
end

-- A name on two lines, broken at the space nearest its middle (six tiles stand side by side).
local function twoLines(name)
    local best
    for at in name:gmatch('() ') do
        if not best or math.abs(at - #name / 2) < math.abs(best - #name / 2) then best = at end
    end
    return best and name:sub(1, best - 1) .. '\n' .. name:sub(best + 1) or name
end

-- Hold E on a car's console: a window with the pictures of the tiles its shape can have. A car of squares and triangles is shown the
-- square one of each pair.
local function chooseTiles(car)
    if car.moving then return end
    local items = {}
    for i, style in ipairs(styles.list(car.shape)) do items[i] = { id = style.id, name = twoLines(style.label), icon = style.icon } end
    local opened, why = window.open({
        title = 'Elevator', hint = 'The car has ' .. styles.label(styles.get(car.style, car.shape), car.shape) .. ' tiles. Choose others.',
        width = 840, groups = { { columns = 6, height = 150, icon = 96, fullColor = true, items = items } }, -- px
        onPick = function(id)
            local now = state.cars[car.key] -- (a scan may have made the car again)
            if now then restyle(now, id) end
        end,
        onFail = function(reason) log('the tiles could not be shown: ' .. reason) end,
    })
    if not opened then log('the tiles could not be shown: ' .. why) end
end

local function retireCar(car)
    giveBackRails(car, 0)
    for i, t in ipairs(car.tiles) do
        if i > 1 then game.detachTile(t) end
        game.showPart(t, false)
        state.tiles[#state.tiles + 1] = t
    end
end

-- The build tool is carrying the car's platform (the Move tool: the platform itself is the preview, put where the player aims): the car stays
-- out of the way, tiles hidden and without collision (they stood in the platform's way: the game raised it, and the car after it, every
-- scan), and the build preview shows the ghost of the car instead. placeCar lays it out and shows it where the platform is put down.
local function hideCar(car)
    if car.hidden then return end
    for _, t in ipairs(car.tiles) do game.showPart(t, false) end
    showRails(car, false)
    car.hidden = true
    state.epoch = state.epoch + 1
    log('a platform is being moved with the build tool: its car is hidden until it is put down')
end

-- Vehicles riding a car (game.lua says why): the ones standing on it when it starts (their root inside its square,
-- from VEHICLE_BELOW under to VEHICLE_ABOVE over its floor), each { path, owed (cm the car moved that the vehicle has
-- not yet: TeleportTo refused it), misses (frames refused in a row) }. Every frame each is moved by as much as the
-- car. One refused RIDER_MISSES frames in a row (wedged against something) or gone is let go. For the ride, their moves
-- ignore the pentashields across the shaft (game.shieldsAcross), as the game lets the player's vehicles through them.
local VEHICLE_BELOW, VEHICLE_ABOVE = 50, 400 -- a landed vehicle's root is 100 to 260 cm above its floor (measured)
local RIDER_MISSES = 30

local function ridersOn(car)
    local list = {}
    for _, v in ipairs(game.vehicles()) do
        if v.z >= car.z - VEHICLE_BELOW and v.z <= car.z + VEHICLE_ABOVE and onCar(car, v) then
            list[#list + 1] = { path = v.path, owed = 0, misses = 0 }
        end
    end
    return list
end

local function carry(riders, dz, shields)
    for i = #riders, 1, -1 do
        local r = riders[i]
        r.owed = r.owed + dz
        if math.abs(r.owed) >= 0.001 then
            local ok = game.carryVehicle(r.path, r.owed)
            if ok then
                r.owed, r.misses = 0, 0
            else
                r.misses = r.misses + 1
                if ok == nil or r.misses >= RIDER_MISSES then
                    table.remove(riders, i)
                    if ok ~= nil then game.vehicleIgnores(r.path, shields, false) end
                    log(ok == nil and 'a vehicle on the car is gone' or 'a vehicle on the car is stuck: it stays where it is')
                end
            end
        end
    end
end

-- A player getting out of a vehicle on a rising car is put where the game worked out the exit spot about 0.2 s
-- before: under the car's floor by then (111 to 117 cm at 650 cm/s, measured), to fall down the shaft. So while a car
-- rises, a player on foot inside its square, feet under its floor by more than CATCH_LAG plus two frames of its
-- travel (riding, the engine's based movement keeps a player within one) and at most CATCH_BELOW, is put back on it.
-- (Going down, the stale spot is above the floor: the player drops onto the car.) Tried in game (2026-12-02): out of
-- the bike on the way up, put back on the car once, and rode on.
local CATCH_LAG, CATCH_BELOW = 30, 400
local function catchPlayer(car, pcPath, dz)
    local w = dz > 0 and pcPath and game.walker(pcPath)
    if not w then return end
    local below = car.z - w.feet
    if below > CATCH_LAG + 2 * math.abs(dz) and below <= CATCH_BELOW and onCar(car, w) and game.stand(w, car.z + 1) then
        log(string.format("the player was %.0f cm under the car's floor (out of a vehicle?): put back on it", below))
    end
end

-- The car's tiles and console at its height car.z (first: its first tile, model: its console model, this frame's).
local function putCar(car, first, model)
    first:K2_SetActorLocation({ X = car.firstX, Y = car.firstY, Z = tileZ(car, car.firstTri) }, false, {}, false)
    if model then
        local s = consoleSpot(car)
        model:K2_SetWorldLocationAndRotation({ X = s.x, Y = s.y, Z = s.z }, { Pitch = 0, Yaw = car.mount.yaw, Roll = 0 }, false, {}, true)
    end
end

local function moveCar(car, toZ, what)
    local fromZ = car.z
    if car.moving or math.abs(toZ - fromZ) < 1 then return end
    car.moving, car.restore = true, nil
    local rails = showRails(car, true)
    shaftDoors.leave(car, fromZ)
    local duration = math.max(1.0, math.abs(toZ - fromZ) / SPEED)
    -- The arrival sound is centred on the stop: half of it plays before the car stops, half after.
    local soundAt = math.max(0, duration - (game.soundLength(ARRIVAL_SOUND) or 0) / 2)
    local openAt = math.max(0, duration - shaftDoors.LEAD) -- the doors open this far into the ride, to be open on arrival
    local riders = ridersOn(car)
    local shields = #riders > 0 and game.shieldsAcross({ x = car.x, y = car.y, yaw = car.yaw, hx = car.hx, hy = car.hy }) or {}
    for _, r in ipairs(riders) do game.vehicleIgnores(r.path, shields, true) end
    local pc = game.player()
    local pcPath = pc and game.pathOf(pc)
    local started = os.clock()
    local done, sounded, opened, handle = false, false, false, nil
    handle = LoopInGameThreadWithDelay(1, function()
        if done then return end
        local elapsed = os.clock() - started
        local t = elapsed / duration
        local first = state.cars[car.key] == car and game.find(car.tiles[1]) or nil
        local model = nil
        if first and car.model then
            model = game.find(car.model)
            if model == nil then car.model = nil end -- platform gone mid-ride: a missed lookup costs ~35 ms, try once
        end
        if first then
            local was = car.z
            car.z = fromZ + (toZ - fromZ) * floors.ease(t)
            putCar(car, first, model)
            if t < 1 and (elapsed < RAIL_S or elapsed > duration - RAIL_S) then
                railPose(car, rails, floors.railRise(elapsed, duration, RAIL_S)) -- they rise at the start and sink before the stop
            end
            carry(riders, car.z - was, shields)
            catchPlayer(car, pcPath, car.z - was)
            if not sounded and elapsed >= soundAt then
                sounded = true
                game.playSound(ARRIVAL_SOUND, car.tiles[1]) -- it follows the car
            end
            if not opened and elapsed >= openAt then
                opened = true
                shaftDoors.arrive(car, toZ)
            end
        end
        shaftDoors.tick()
        if first == nil or t >= 1 then
            done, car.moving = true, false
            if first then railPose(car, rails, 1) end -- back where layRails put them, hidden, for the next ride
            showRails(car, false)
            shaftDoors.finish(car)
            pcall(CancelDelayedAction, handle)
            for _, r in ipairs(riders) do game.vehicleIgnores(r.path, shields, false) end
            if first then
                parked.remember(stopped, car.anchor, car.z)
                local saved, err = parked.save(PARKED_FILE, stopped)
                if not saved then log('where the car stopped is not saved: ' .. tostring(err)) end
                local n = #riders -- the vehicles that arrived with the car
                log(n == 0 and what or string.format('%s, carrying %d vehicle%s', what, n, n == 1 and '' or 's'))
            end
        end
    end)
end

local function rideCar(car, dir)
    if car.moving then return end
    -- By the car's real height, not its nearest floor: it may stand where a console was removed.
    local levels, heights = carLevels(car), {}
    for i, f in ipairs(levels) do heights[i] = levelZ(car, f) end
    local i = floors.step(heights, car.z, dir)
    if i == nil then
        return log(string.format('no floor %s the car (%d floor%s)', dir > 0 and 'above' or 'below', #levels, #levels == 1 and '' or 's'))
    end
    moveCar(car, heights[i], string.format('car: %s to %s (floor %d of %d)', dir > 0 and 'up' or 'down',
        levelName(levels[i], i, homeIndex(levels)), i, #levels))
end

-- Sends the car to floor i of levels; `what` makes the log line from the floor's name, i and the number of floors.
local function sendCar(car, levels, i, what)
    if car.moving then return end
    local z = levelZ(car, levels[i])
    local name = levelName(levels[i], i, homeIndex(levels))
    if math.abs(car.z - z) < 1 then return log('car is already at ' .. name) end
    moveCar(car, z, string.format(what, name, i, #levels))
end

local function callCar(car, stop)
    local levels = carLevels(car)
    sendCar(car, levels, floors.levelAt(levels, stop.z), 'car called to %s (floor %d of %d)')
end

-- The car console the player looks at: { key = its platform's address, at = os.clock() of the last prompt poll or of our own check
-- that the crosshair is still on it, real = os.clock() of the last poll by the GAME, assist = our own check is holding the look }.
local looking = { key = nil, at = -math.huge, real = -math.huge, assist = false }

local function lookedAt()
    if os.clock() - looking.at > LOOK_S then return nil end
    return state.cars[looking.key]
end

-- Number key n while the player looks at a car's console: its n-th floor from the bottom (levels count upwards).
local function pickFloor(n)
    local car = lookedAt()
    if not car then return end
    local levels = carLevels(car)
    if n <= #levels then sendCar(car, levels, n, 'car: to %s (floor %d of %d, number key)') end
end

-- ---- the teleporter (call consoles with no car in their column; kept as it was in 0.1) ----------------------------
local busyUntil = 0

local function teleportFrom(origin, dir)
    local now = os.clock()
    if now < busyUntil then return end
    local pc, pawn = game.player()
    if not pc then return end
    if not game.call(function() return pawn:HasAuthority() end) then
        return log('this world is hosted by another player: the elevator only works in your own world')
    end
    local consoles = state.consoles
    local dest, to, count, from = floors.target(consoles, origin, dir, reach(), GAP)
    if dest == nil then
        return log(string.format('no floor %s floor %d of %d', dir > 0 and 'above' or 'below', from or 0, count or 0))
    end
    local target, _, turn = floors.relocate(game.location(pawn), 0, origin, dest)
    busyUntil = now + 1.0
    -- Fade out, move, fade in. The fade-in is scheduled before the move so a failed move cannot leave the screen black.
    local faded = FADE and game.fade(pc, 0, 1, FADE_OUT_MS / 1000, true)
    local moveAfter = faded and FADE_OUT_MS or 1
    ExecuteInGameThreadWithDelay(moveAfter, function()
        local ok, done, how = pcall(game.teleport, target, turn, dest)
        if ok and done then
            log(string.format('teleport: floor %d -> %d of %d (%s)', from, to, count, how))
        else
            log(string.format('teleport to floor %d of %d failed: %s', to, count, tostring(ok and how or done)))
        end
    end)
    if faded then
        ExecuteInGameThreadWithDelay(moveAfter + HOLD_MS, function()
            local pc2 = game.player()
            if pc2 then game.fade(pc2, 1, 0, FADE_IN_S, false) end
        end)
    end
end

-- ---- prompts: what each line does --------------------------------------------------------------------------------
local function isOurs(actor)
    if game.call(function() return actor:GetClass():GetFName():ToString() end) ~= PIECE_CLASS then return false end
    local row = game.rowOf(actor)
    return row == CALL_CONSOLE or CARS[row] ~= nil
end

local function onUse(line, actor)
    local key = actor:GetAddress()
    local car = state.cars[key]
    if car then -- the console on a car
        if line == 'up' then return rideCar(car, 1) end
        if line == 'down' then return rideCar(car, -1) end
        if line == 'tiles' then return chooseTiles(car) end
        return
    end
    for _, stop in ipairs(state.consoles) do
        if stop.key == key then
            local near = carNear(stop)
            if near and line == 'call' then return callCar(near, stop) end
            if not near and (line == 'up' or line == 'down') then return teleportFrom(stop, line == 'up' and 1 or -1) end
            return
        end
    end
end

-- A line's text on one of our pieces, when it is not the usual one: the tile line names the car's tiles.
local function textFor(line, actor)
    local car = line == 'tiles' and state.cars[actor:GetAddress()]
    if not car then return nil end
    return 'Change tiles (' .. styles.label(styles.get(car.style, car.shape), car.shape) .. ')' -- (the car's shape: a triangle style asked for as a square one gives Observer Floor)
end

-- The game polls the prompt of the piece the player looks at: remember a car's console.
local function onLook(actor)
    local key = actor:GetAddress()
    if state.cars[key] then looking.key, looking.at, looking.real, looking.assist = key, os.clock(), os.clock(), false end
end

-- A car console's title: where the car is, then its floors, the top one first like the building, numbered for the
-- keys from 1 for the lowest (a 10th floor and above are listed without a number).
local function carTitle(car)
    local levels = carLevels(car)
    local home = homeIndex(levels)
    local title = 'Elevator'
    if not car.moving then
        for i, f in ipairs(levels) do
            if math.abs(levelZ(car, f) - car.z) < 1 then title = 'Elevator (' .. levelName(f, i, home) .. ')' end
        end
    end
    if #levels < 2 then return title end
    local lines = { title }
    for i = #levels, 1, -1 do
        lines[#lines + 1] = (i <= #FLOOR_KEYS and (i .. '   ') or '    ') .. levelName(levels[i], i, home)
    end
    return table.concat(lines, '\n')
end

-- ---- the scan: cars from platforms, call consoles snapped, prompts and titles ------------------------------------
local function snapConsole(piece)
    local car = carNear(piece)
    local own = frameFor(piece)
    local f = car and car.shape == 'square' and car.frame or own -- (a car of triangles, or of both, has no square grid of its own)
    local stop = { key = piece.key, x = piece.x, y = piece.y, z = piece.z, yaw = piece.yaw, custom = game.customName(piece.actor),
        grid = f and f.yaw or 0 } -- grid: the building grid's yaw, for the column's square
    local model = game.model(piece.actor)
    if model then game.fitConsole(piece.actor, model, 'call') end
    -- on a triangle floor, by no car or a triangle car: the triangle's own 3 corner spots; anywhere else its cell's 8 (a car's
    -- grid in its shaft: a console on a triangle floor beside a square car goes by that car, as before 1.1)
    local onTri = own and own.tri and (not car or car.shape ~= 'square')
    local m = model and ((onTri and floors.triConsoleSpot(piece, piece.yaw, own.tri, game.STEP))
        or (f and floors.consoleSpot(piece, piece.yaw, f, game.STEP, CELL_HALF)))
    if m then
        stop.x, stop.y, stop.yaw = m.x, m.y, m.yaw
        game.placeModel(model, { x = m.x, y = m.y, z = piece.z + SIT }, stop.yaw)
    end
    local prompt = game.prompt(piece.actor)
    if prompt and model then game.followModel(prompt, model) end
    game.hideDecals(piece.actor)
    return stop
end

-- Titles and prompt lines, once the cars and consoles of this scan are known. `platforms` and `consoles` hold this
-- scan's actors (same frame).
local function dress(platforms, consoles)
    -- only where one stands: the game's Manage class is not loaded in a map without a base, and looking for it there costs two misses of
    -- 28 ms every second (the Storage Sorter's stutter after travelling to Arrakeen, 2026-12-14)
    if #platforms == 0 and #consoles == 0 then return end
    local lines = {}
    for _, name in ipairs({ 'call', 'up', 'down', 'tiles', 'manage' }) do lines[name] = prompts.class(name) end
    if not (lines.call and lines.up and lines.down and lines.manage) then return end -- lines.tiles is optional
    -- consoles
    for _, item in ipairs(consoles) do
        local stop, prompt = item.stop, game.prompt(item.actor)
        if prompt then
            local car = carNear(stop)
            local title
            if car then
                local levels = carLevels(car)
                local i = floors.levelAt(levels, stop.z)
                title = stop.custom ~= '' and stop.custom or levelName(levels[i], i, homeIndex(levels))
                game.setPrompts(prompt, { lines.call, lines.manage })
            else
                local _, i = floors.floors(state.consoles, stop, reach(), GAP)
                title = stop.custom ~= '' and stop.custom or floors.floorName(i or 1, nil)
                game.setPrompts(prompt, { lines.up, lines.down, lines.manage })
            end
            game.setHeader(prompt, title)
        end
    end
    -- the consoles on cars
    for _, item in ipairs(platforms) do
        local car, prompt = state.cars[item.key], game.prompt(item.actor)
        if car and prompt then
            game.setPrompts(prompt, { lines.up, lines.down, lines.tiles })
            game.setHeader(prompt, carTitle(car))
        end
    end
end

-- A car comes back to the floor where it last stopped (parked.txt) once that floor is found in its shaft: a call console
-- at that height (the world streams in, so its consoles may come a little after its platform: RESTORE_SCANS scans are
-- given). Dropped if the car rides first, or when its floor is gone.
local RESTORE_SCANS = 10
local function restore(car)
    local levels = carLevels(car)
    local i = floors.levelAt(levels, car.restore)
    local z = i and levelZ(car, levels[i])
    if z and math.abs(z - car.restore) < 1 then
        car.restore, car.z = nil, z
        local first = game.find(car.tiles[1])
        if first then putCar(car, first, car.model and game.find(car.model)) end
        log('car back at ' .. levelName(levels[i], i, homeIndex(levels)) .. ', where it last stopped')
        return
    end
    car.restoreScans = car.restoreScans + 1
    if car.restoreScans >= RESTORE_SCANS then
        car.restore = nil
        log('the floor the car last stopped at is not in its shaft any more: it stays at its platform')
    end
end

local function scan()
    local pc, pawn = game.player()
    if not pc then return end
    local world = game.worldKey(pawn)
    if world ~= state.world then reset(world) end
    local seen, platforms, callers = {}, {}, {}
    local carried = ghosts.carried() -- the pieces the build tool is moving: not placed yet
    for _, piece in ipairs(game.pieces(PIECE_CLASS, ROWS)) do
        local size = CARS[piece.row]
        if size then
            local car = state.cars[piece.key]
            if carried[piece.key] or piece.moving then -- the build tool's addresses, or the game's own flag on the piece
                if car then
                    seen[piece.key] = true
                    if not car.moving then hideCar(car) end
                end
            else
                seen[piece.key] = true
                if car == nil then
                    car = newCar(piece.key, pawn, piece, size)
                    state.cars[piece.key] = car
                elseif not car.moving then
                    if car.hidden or moved(car.anchor, piece) then
                        if not placeCar(car, piece, pawn) then -- a tile could not be made: the car starts again next scan
                            state.cars[piece.key] = nil
                            retireCar(car)
                        end
                    else
                        mountConsole(car, piece.actor)
                    end
                end
            end
            platforms[#platforms + 1] = { key = piece.key, actor = piece.actor }
        else
            callers[#callers + 1] = piece
        end
    end
    for key, car in pairs(state.cars) do
        if not seen[key] then
            state.cars[key] = nil
            state.epoch = state.epoch + 1
            retireCar(car)
            -- A variable platform that goes with the player beside it was demolished: its shape goes with it (a platform built
            -- there later is a new one). Gone with the player far away, it is only out of the world's streaming: the shape stays.
            -- So it does when every piece of ours goes in the same scan: a quit or a trip takes them all at once, with the player
            -- still standing there for a moment, and a demolish takes one.
            local near, here = pcall(game.location, pawn)
            local others = next(seen) ~= nil or #callers > 0
            local demolished = car.var and others and near and (here.x - car.anchor.x) ^ 2 + (here.y - car.anchor.y) ^ 2 <= DEMOLISH_NEAR ^ 2
            if demolished and shapes.forget(savedShapes, car.anchor) then saveShapes() end
            log('a platform is gone: its car is hidden' .. (demolished and ', and its shape forgotten (demolished)' or ''))
        end
    end
    local stops, consoles = {}, {}
    for _, piece in ipairs(callers) do
        local stop = snapConsole(piece)
        stops[#stops + 1] = stop
        consoles[#consoles + 1] = { stop = stop, actor = piece.actor }
    end
    state.consoles = stops
    for _, car in pairs(state.cars) do
        if car.restore and not car.moving then restore(car) end
    end
    for _, car in pairs(state.cars) do
    end
    dress(platforms, consoles)
end

-- ---- start -------------------------------------------------------------------------------------------------------
local windowOn, noWindow = window.start(log)
if not windowOn then log('Change tiles does nothing: ' .. noWindow) end
local promptsOn = prompts.install({ isOurs = isOurs, onUse = onUse, log = log, textFor = textFor, onLook = onLook })

-- Number keys 1-9 pick a floor from the car console's list. UE4SS calls key binds outside the game thread.
for n, name in ipairs(FLOOR_KEYS) do
    RegisterKeyBind(Key[name], function()
        ExecuteInGameThread(function()
            local ok, err = pcall(pickFloor, n)
            if not ok then log('floor key error: ' .. tostring(err)) end
        end)
    end)
end

-- While the player looks at a car's console, the hotbar's keys 1-8 are off, so a floor key does not also use a
-- hotbar slot. Checked 10 times a second; `muted` is true only while this mod switched them off.
local muted = false

-- The user's report (2026-12-13): after the character was moved for a door setting (G.hop), a floor key used the hotbar slot of its number
-- instead, until they looked away from the console and back. Two ways the lock can be lost while the player still looks at the console are
-- covered here, whichever one it was:
--  1. The game stopped polling the console's prompt (so `looking` ran out): only within HOP_S after a hop (the game also stops polling
--     when the inventory or the map opens, and then the hotbar must work), and ASSIST_S after the game's last poll, the crosshair is
--     checked (a line trace from the camera, G.aimedAt); while it stays on the console the game last reported the look goes on (the
--     lock stays, the floor key works). It ends when the crosshair leaves the console; the game's own polls take over when they resume.
--  2. The game dropped the input context this mod added (the loop thought the lock was on): it is asked for every 100 ms and set again.
local lookError
local droppedAt = -math.huge
game.onHopDrift = function(text) log('hop check: ' .. text) end
local function assistLook()
    local age = os.clock() - looking.real
    if age <= LOOK_S then looking.assist = false return end
    if not looking.key or not state.cars[looking.key]
        or not (looking.assist or (age <= ASSIST_S and os.clock() - lastHop <= HOP_S)) then looking.assist = false return end
    local seen, name = game.aimedAt(AIM_CM)
    if seen == looking.key then
        looking.at, looking.assist = os.clock(), true
        if age > 1 and os.clock() - lastHop < 30 and not hopLogged then
            hopLogged = true
            log('hotbar: the game stopped polling the console after the character was moved; the crosshair is still on it, so the hotbar stays off')
        end
        return
    end
    looking.assist = false
    if age > 0.5 and os.clock() - lastHop < 30 and not hopLogged then
        hopLogged = true
        log('hotbar: the game stopped polling the console after the character was moved; the crosshair is on '
            .. tostring(name and name:match('^%S+ (.+)$') or 'nothing') .. ', not on it')
    end
end

local function holdMute()
    local want = lookedAt() ~= nil
    if want == muted then
        if want and game.shortcutsMuted() == false then -- the game dropped our context: set it again
            muted = game.muteShortcuts(true)
            if os.clock() - droppedAt > 5 then log('hotbar: the game had dropped the lock on the floor keys; set again') end
            droppedAt = os.clock()
        end
        return
    end
    if want then muted = game.muteShortcuts(true) else game.muteShortcuts(false) muted = false end
end

LoopInGameThreadWithDelay(100, function()
    local okLook, errLook = pcall(assistLook)
    if not okLook and errLook ~= lookError then lookError = errLook log('hotbar look check error: ' .. tostring(errLook)) end
    local ok, err = pcall(holdMute)
    if not ok then muted = false log('hotbar switch error: ' .. tostring(err)) end
end)

-- The build preview of call consoles and platforms shows the console where it will stand, by the same rules as the
-- scan (floors.consoleSpot: its cell's nearest spot; a call console in a car's shaft uses the car's grid). So new
-- pieces are built and saved at their spot, and the scan has nothing to move on them.
local kinds = { [CALL_CONSOLE] = 'call' }
for row, size in pairs(CARS) do kinds[row] = size.tri and 'triangle' or (size.var and 'variable' or 'platform') end
preview.install({
    kinds = kinds,
    grid = function(p, pawn, ignore) return game.grid(p, pawn, ignore) end,
    target = function(kind, aim, frame, yaw)
        if kind == 'triangle' or (kind == 'variable' and frame.tri) then -- a triangle platform, or a variable one on a triangle floor: its triangle's spots, the Alt+wheel in steps of 30 degrees
            local m = floors.triConsoleSpot(aim, yaw, triBase(aim, yaw, frame), game.STEP)
            m.step = 30
            return m
        end
        if kind == 'call' then
            local car = carNear(aim)
            if frame.tri and (not car or car.shape ~= 'square') then -- as snapConsole
                local m = floors.triConsoleSpot(aim, yaw, frame.tri, game.STEP)
                m.step = 30
                return m
            end
            frame = car and car.shape == 'square' and car.frame or frame
        end
        return floors.consoleSpot(aim, yaw, frame, game.STEP, CELL_HALF)
    end,
    -- The car a platform would have at `spot` ({ x, y, z, yaw }: where its console will stand, as `target` gives it), for the
    -- ghost: its tiles { mesh, x, y, z, yaw } as the scan will lay them (the same planner, the grid found from the spot the
    -- same way, the style chosen for a platform there before, else the shape's default), and the plan (planCar). Nil when
    -- there is no ghost to show: a call console, and a car that stands where this one would (the platform was just built, maybe a
    -- few cm off the spot, a click while the preview was still gliding: the scan snaps it to the same place).
    -- ctx: an object of the world, ignore: what the look down skips (the preview and its brush).
    car = function(row, spot, ctx, ignore)
        local size = CARS[row]
        if not size then return nil end
        -- a platform stands at the spot already (the crosshair on a built console: its spot, from frame to frame): no plan needed
        for _, car in pairs(state.cars) do
            local a = not car.hidden and car.anchor -- a hidden car (its platform is being moved) stands nowhere
            if a and math.abs(a.x - spot.x) < 30 and math.abs(a.y - spot.y) < 30 and math.abs(a.z - spot.z) < 100 then return nil end
        end
        -- a variable platform put back where it was (a Move cancelled) keeps its shape: the ghost shows that one
        local saved = size.var and shapes.find(savedShapes, spot) or nil
        local plan = planCar(size, spot, not saved and gridFrame(spot, ctx, ignore) or nil, previewRead, saved)
        for _, car in pairs(state.cars) do
            if car.anchor and not car.hidden and math.abs(car.anchor.z - spot.z) < 100 and math.abs(car.x - plan.x) < 30 and math.abs(car.y - plan.y) < 30 then return nil end
        end
        local shape = plan.kind or (plan.tris and 'triangle' or 'square')
        local style = styles.get(styles.find(choices, spot), shape)
        local tiles = {}
        for i, t in ipairs(plan.spots) do
            local own = styles.tile(style, shape, t.tri) -- (a mixed car's triangles show their own style)
            tiles[i] = { mesh = own.mesh, x = t.x, y = t.y, z = spot.z + LIFT - own.surface, yaw = t.yaw } -- z as tileZ, for a car at home
        end
        return tiles, plan
    end,
    ghost = ghost,
    epoch = function() return state.epoch end,
    log = log,
})

-- The NBS Settings menu (F10), when installed: it shows mod.ini's settings, writes the file and asks us to apply it.
-- Without it, step() costs one shared-variable read.
local about = manifest()
-- mod.ini changed (the NBS Settings menu or Mod Settings wrote it): read it again and apply it.
local function applySettings()
    loadSettings()
    shaftDoors.settings()
    for _, car in pairs(state.cars) do remount(car) end -- call consoles snap again by themselves
    log('settings applied: ' .. settingsText())
    return true
end
local menu = NBS.new({
    id = 'Elevator', name = 'Elevator', version = about.version, author = about.author,
    folder = ROOT:match('([^/]+)$'), ini = 'mod.ini', onApply = applySettings,
})
-- Mod Settings (NckDotCom's menu), when installed: same file, same apply.
-- (the link is WiseCore's: Scripts/shared/mod_settings_link.lua, found by NativeSharedFolder)
local linked, linkWhy = pcall(function()
    dofile(NativeSharedFolder() .. '/mod_settings_link.lua').start({ id = 'Elevator', root = ROOT, log = log, onApply = applySettings })
end)
if not linked then log('Mod Settings link: ' .. tostring(linkWhy)) end
pcall(menu.status, menu, promptsOn and 'on' or 'part',
    promptsOn and '' or 'prompts are off: a game interaction class is missing (see the UE4SS log)')

local lastError, errors, linkFailed = nil, 0, false
LoopInGameThreadWithDelay(SCAN_MS, function()
    local ok, err = pcall(scan)
    if not ok then
        errors = errors + 1
        if err ~= lastError or errors % 60 == 1 then
            log('scan error (' .. errors .. '): ' .. tostring(err))
            pcall(menu.warn, menu, 'scan error: ' .. tostring(err))
        end
        lastError = err
    end
    local linked, why = pcall(menu.step, menu)
    if not linked and not linkFailed then
        linkFailed = true
        log('NBS Settings link error: ' .. tostring(why))
    end
end)

log(string.format('ready (%s): prompts %s; %s', about.version, promptsOn and 'on' or 'OFF', settingsText()))
