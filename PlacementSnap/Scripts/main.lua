-- Placement Snap (single-player): placeables built or moved on building tiles turn in 45-degree steps of the tiles'
-- grid, and a placeable aimed near one of the same kind snaps flush beside it, at its angle. Both act on the game's
-- own build preview before the click, so the game itself builds and saves the snapped angle and position: nothing is
-- re-applied at load, and the mod never touches the save. Each snap can be switched off at once in the settings, and
-- holding the free key (Left Shift unless changed) places freely.
--
-- How (measured in game through the DevBridge, 2026-11-28, build 26592269):
-- - The player's build handler (pawn.m_DuneBuildSystemComponent.m_BrushHandler, a BuildingSystemBrushHandler) keeps
--   the preview's free rotation (m_FreeRotation: the game changes its yaw as the player turns and on Alt+wheel, and
--   shows it rounded to 5 degrees) and a position offset it adds to its own spot (m_FreeTranslate: cm, world axes,
--   not limited). Written, the preview glides there in about 0.2 s, and the item is built where the preview stands,
--   at its angle (a chest set to 35 degrees was built at 35.000).
-- - Alt+wheel turns by BuildingSettings' m_FreeRotateSpeed (5 degrees) per notch. While this mod turns the preview it
--   sets that to 45, so one notch is one 45-degree step, and puts the game's value back after.
-- - After a placement the game keeps the preview and its offset; another item gets a new preview with the offset back
--   at 0. So the mod takes its own share of the offset out when it stops snapping, unless the game has reset it.
-- - The grid is the building whose tile is under the preview: a line trace down, the building actor's yaw.
-- - The same kind is the preview's exact class and its building type (placeable row): FindAllOf also finds
--   subclasses, and WiseCore pieces share their base's class (a Blood Tank is an Improved Blood Purifier with its own
--   row; 0.3.2 measured tanks by a purifier and spaced them a tank apart, 2026-12-02). The spots are the four sides of
--   each placed item of the kind, spaced by the wider of its model and the game's placement box. The point the camera
--   looks at picks the spot, so the gliding preview never feeds back into the choice, and only with the crosshair on
--   a floor: the game judges the surface under the crosshair ("Invalid surface orientation" on another item's side).
-- - The game's placement check also uses collision shapes and corner probes that differ per item (a hidden box on
--   chests, the animated model on wind turbines, corner probes past the model on water cisterns: 0.1.0 snapped those
--   into refused spots). So the mod reads the game's verdict (the build indicator's events, every frame) and moves a
--   refused snapped spot out 5 cm at a time until the game accepts it, keeping that distance per item and side for the
--   session (snap.judge). Only when nothing but items of the kind stands in the spot (the engine lists what is inside
--   the game's placement box there): 0.3.0 stepped away from a wall and, once No Placement Block was switched on
--   mid-way, kept the far-out distance. Unfinished steps are undone, nothing is stepped or learned while No Placement
--   Block has taken the game's overlap check out of the item's row (it snaps flush then), and changing a setting
--   forgets what was learned.
-- - Left alone, as the game positions them itself: items the player may not rotate (banners, wall lamps), items
--   aligned to the ground (thumpers, stilltents, probes), socket-only items (doors), and vehicles.
-- Settings: mod.ini, the launcher's gear, or the NBS Settings menu (F10), which applies them at once.
-- Cost: with no placeable preview out, a player lookup 4 times a second (0.3 ms each). With one, per frame a few field
-- reads and writes and two short line traces (0.02 ms each), and a listing of the item's class every 2 s.
-- No UObject is kept between frames, except class objects and class defaults, which the engine never frees.
--
-- RULE (from the Elevator): check valid(o) before using any object from a property or a lookup. UE4SS's own methods
-- on a null object crash the game, and pcall cannot catch that.
local TAG = '[PlacementSnap] '
local ROOT = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/Scripts/[^/]+$')
-- DEBUG build only: Scripts/trail.lua (source: tools/trail.lua; the release zip never has it) writes every call this mod makes into the game to
-- trail_a.txt / trail_b.txt in this folder, so the last line after a crash names the call. It must run before anything else registers a callback.
do
    local f = io.open(ROOT .. '/Scripts/trail.lua', 'r')
    if f then
        f:close()
        local ok, err = pcall(function() dofile(ROOT .. '/Scripts/trail.lua')({ dir = ROOT, limit = 20000 }) end)
        print(ok and (TAG .. 'DEBUG build: every call into the game is written to ' .. ROOT .. '/trail_a.txt and trail_b.txt\n') or (TAG .. 'DEBUG build: trail.lua failed: ' .. tostring(err) .. '\n'))
    end
end
local snap = dofile(ROOT .. '/Scripts/snap.lua')
local NBS = dofile(ROOT .. '/Scripts/nbs_settings_client.lua')

local PLACEABLE_BRUSH = '/Script/DuneSandbox.PlaceableBrush'
local VEHICLE_BRUSH = '/Script/DuneSandbox.VehiclePlaceableBrush'   -- a PlaceableBrush too
local BUILDING = '/Script/DuneSandbox.BuildingBase'
local BUILDING_SETTINGS = '/Script/DuneSandbox.Default__BuildingSettings'
local KISMET = '/Script/Engine.Default__KismetSystemLibrary'
local MESH = '/Script/Engine.StaticMeshComponent'
local PLACED = '/Script/DuneSandbox.BuildingPlayerCharacterComponent:OnPlaceableSpawned'
-- The on-screen build indicator. The game calls these Blueprint events every frame with its placement verdict and
-- the refusal's text; they are the mod's way to ask the game whether a snapped spot is placeable. (The handler's
-- OnUpdateBrushCanBePlaced and UpdateCanBePlacedWidget never reach Lua hooks: the game calls them directly.)
local INDICATOR = '/Game/Dune/Systems/Building/Widgets/W_CanBuildIndicator.W_CanBuildIndicator_C:'
local FLOOR_NZ = 0.7         -- a surface whose normal points at least this much up is a floor
-- The shared variable (UE4SS ModRef) another mod sets to the address of a preview it steers itself: the Elevator,
-- for its call consoles and platforms. This mod leaves that preview alone.
local CLAIM = 'PreviewSteeredBy'
-- The game's overlap check. No Placement Block takes it out of the placeable rows (and puts it back) while the game
-- runs; without it, items of a kind may stand flush, and nothing about spacing can be learned.
local OVERLAP_CHECK = '/Script/DuneSandbox.PlaceableCanBePlaced'
local RULES_S = 1            -- an item's rules are read again this often
-- What stands in a refused spot: the engine lists what is inside the game's placement box there (a box sweep of no
-- length, every object type). Only parts that block the player count: walls, items' collision boxes and models, the
-- player. Trigger and biome volumes, base-claim boxes and interaction areas only overlap.
local ALL_TYPES = {}
for i = 0, 31 do ALL_TYPES[#ALL_TYPES + 1] = i end
local PAWN_CHANNEL, BLOCK = 2, 2 -- ECC_Pawn, ECR_Block
local STEP = 45              -- degrees: the Alt+wheel step while this mod turns the preview
local LOOK_S = 0.25          -- the player is looked for this often while no preview is out
local MENU_S = 0.25          -- the settings menu is answered this often
local SIGHT_CM = 3000        -- the camera's line of sight is followed this far
local DOWN_CM = 400          -- the building is looked for this far under the preview
local GRID_CM, GRID_S = 25, 0.5   -- ... again once the preview has moved this far, or this long after
local GATHER_S = 2           -- placed items of the kind are listed again this often while a preview is out
local GATHER_CM = 2500       -- ... within this distance of the aim
local REGATHER_CM = 750      -- ... and at once when the aim is this far from where they were listed
local VISIBILITY = 0         -- TraceTypeQuery1, the Visibility channel
local NO_COLOUR = { R = 0, G = 0, B = 0, A = 0 }
local ZERO = { x = 0, y = 0, z = 0 }

local function log(text) print(TAG .. text .. '\n') end
local function call(f) local ok, v = pcall(f) if ok then return v end end
local function valid(o) -- a live UObject (UE4SS userdata, or a test double with IsValid)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end
local function vec(v)
    if v == nil then return nil end
    local x, y, z = call(function() return v.X end), call(function() return v.Y end), call(function() return v.Z end)
    if type(x) == 'number' and type(y) == 'number' and type(z) == 'number' then return { x = x, y = y, z = z } end
end
local function V(p) return { X = p.x, Y = p.y, Z = p.z } end
local function add(a, b) return { x = a.x + b.x, y = a.y + b.y, z = a.z + b.z } end
local function addressOf(o) return call(function() return o:GetAddress() end) end

-- Class objects and class defaults: the engine never frees them, so they are found once and kept.
local fixed = {}
local function permanent(path)
    if fixed[path] then return fixed[path] end
    local o = call(function() return StaticFindObject(path) end)
    if valid(o) then fixed[path] = o return o end
end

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

local cfg = { rotation = true, same = true, reach = 75, key = 'LeftShift', fkey = nil }
local function loadSettings()
    local ini = readIni(ROOT .. '/mod.ini')
    local function flag(name, default)
        local v = ini['PlacementSnap.' .. name]
        if v == nil then return default end
        v = v:lower()
        return v == 'true' or v == '1' or v == 'yes'
    end
    cfg.rotation = flag('SnapRotation', true)
    cfg.same = flag('SnapToSame', true)
    local reach = tonumber(ini['PlacementSnap.SnapDistance'])
    cfg.reach = reach and math.floor(math.max(10, math.min(500, reach))) or 75
    local key = ini['PlacementSnap.FreeKey'] or ''
    cfg.key = key:match('^[%w_]+$') and key or 'LeftShift'   -- an Unreal key name, as the launcher stores it
    cfg.fkey = nil
end
loadSettings()

local function settingsText()
    return string.format('45-degree rotation %s, same-item snap %s within %d cm, free key %s',
        cfg.rotation and 'on' or 'off', cfg.same and 'on' or 'off', cfg.reach, cfg.key)
end

-- The mod's version and author, from mod.json.
local function manifest()
    local f = io.open(ROOT .. '/mod.json', 'r')
    local text = f and f:read('a') or ''
    if f then f:close() end
    return { version = text:match('"version"%s*:%s*"([^"]*)"') or '?', author = text:match('"author"%s*:%s*"([^"]*)"') or '' }
end

-- ---- state -------------------------------------------------------------------------------------------------------
-- handlerPath: the build handler's path while a placeable preview is out (it is then looked up by path), else nil.
-- rot = { intent, written }: see snap.follow. pos = { ours, wrote, brush }: this mod's share of the game's position
--   offset, the offset as last written, and the address of the preview it was written for.
-- speed: the game's own Alt+wheel step while ours is in place, else nil.
-- kinds: per class address { at, name, row, allowed, box, model, spacing }; kind: the preview's.
-- items: placed items of the kind near the aim, as plain numbers ({ x, y, z, yaw }). spot: the spot snapped to.
-- grid: the building under the preview ({ at, t, yaw }).
-- kinds[at].sides: per side of the item (snap.spots' order), { extra, confirmed, start } (see snap.judge).
-- refused: spots the game would not take, skipped until the aim moves away. settled: passes the preview has stood on
-- its spot. verdict: the game's latest placement verdict ({ can, reason, t }), once its events are hooked.
local S = {
    handlerPath = nil, nextLook = 0, nextMenu = 0,
    rot = { intent = 0, written = nil },
    pos = { ours = ZERO, wrote = nil, brush = nil },
    speed = nil,
    kinds = {}, kind = nil,
    items = {}, gathered = nil, gatheredAt = -math.huge, dirty = true,
    spot = nil, refused = {}, settled = 0, trying = nil,
    grid = { at = nil, t = -math.huge, yaw = nil },
    verdict = { hooked = false, nextTry = -math.huge, can = nil, reason = '', t = -math.huge },
}

-- ---- the player's build handler and preview ----------------------------------------------------------------------
local function pathOf(o) return call(function() return o:GetFullName():match('^%S+ (.+)$') end) end

local function lookForHandler()
    local pc = call(function() return FindFirstOf('DunePlayerController') end)
    local pawn = valid(pc) and call(function() return pc.Pawn end)
    local comp = valid(pawn) and call(function() return pawn.m_DuneBuildSystemComponent end)
    local h = valid(comp) and call(function() return comp.m_BrushHandler end)
    if valid(h) then return h end
end

-- By path while a preview is out (0.01 ms), else with FindFirstOf (0.3 ms) at most every LOOK_S. A path is only
-- looked up while its object was there the pass before: a lookup that misses costs tens of ms.
local function handler(now)
    if S.handlerPath then
        local h = call(function() return StaticFindObject(S.handlerPath) end)
        if valid(h) then return h end
        S.handlerPath = nil
    end
    if now < S.nextLook then return nil end
    S.nextLook = now + LOOK_S
    return lookForHandler()
end

-- The preview of a placeable (not a building piece, not a vehicle): its brush and its hologram actor.
local function placeablePreview(h)
    local brush = call(function() return h.m_BuildableBrush end)
    if not valid(brush) then return nil end
    local placeable, vehicle = permanent(PLACEABLE_BRUSH), permanent(VEHICLE_BRUSH)
    if not placeable or call(function() return brush:IsA(placeable) end) ~= true then return nil end
    if vehicle and call(function() return brush:IsA(vehicle) end) == true then return nil end
    local preview = call(function() return brush.m_PlaceableBlueprint end)
    if valid(preview) then return brush, preview end
end

-- ---- the kind of item: the game's own data for it ----------------------------------------------------------------
local function placeableRow(name)
    for _, subsystem in ipairs(call(function() return FindAllOf('BuildingSubsystem') end) or {}) do
        local dt = valid(subsystem) and call(function() return subsystem.m_PlaceableDataTable end)
        local row = valid(dt) and call(function() return dt:FindRow(name) end)
        if row then return row end
    end
end

-- The game's placement box for the item (the box its overlap check uses): { off, ext (cm, in the item's axes), yaw }.
local function placementBox(row)
    local box = call(function() return row.m_PlaceableBoxesData.m_PlacementCheckBox end)
    local e = box and vec(call(function() return box.m_Extent end))
    if not e or e.x <= 0 or e.y <= 0 then return nil end
    local q = call(function() return box.m_LocalRotation end)
    local yaw = q and call(function() return snap.quatYaw({ X = q.X, Y = q.Y, Z = q.Z, W = q.W }) end) or 0
    return { off = vec(call(function() return box.m_LocalOffset end)) or ZERO, ext = e, yaw = yaw }
end

-- An actor's kind: its class (by address) and its building type, "address/row" ("address/" for actors with no row).
local function identity(actor)
    local cls = valid(actor) and call(function() return actor:GetClass() end)
    local at = valid(cls) and addressOf(cls)
    if not at then return nil end
    return at .. '/' .. (call(function() return actor.m_BuildingType.Name:ToString() end) or '')
end

local function kindOf(preview)
    local cls = call(function() return preview:GetClass() end)
    local at = valid(cls) and addressOf(cls)
    local name = at and call(function() return cls:GetFName():ToString() end)
    if not name then return nil end
    local id = identity(preview)
    local k = S.kinds[id]
    if k and k.name == name then return k end
    k = { at = at, id = id, name = name, allowed = true, sides = { { extra = 0 }, { extra = 0 }, { extra = 0 }, { extra = 0 } } }
    k.row = call(function() return preview.m_BuildingType.Name:ToString() end)
    local row = k.row and placeableRow(k.row)
    if row then
        k.allowed = call(function() return row.m_AllowRotationByPlayer end) ~= false
            and call(function() return row.m_bForceAutoAlign end) ~= true
            and call(function() return row.m_bMustBeAttachedToSocket end) ~= true
        k.pbox = placementBox(row)
        k.box = k.pbox and snap.boxWidths(k.pbox.ext.x, k.pbox.ext.y, k.pbox.yaw)
    end
    S.kinds[id] = k
    log(string.format('%s (%s): %s, placement box %s', name, k.row or 'no placeable row',
        k.allowed and 'snaps' or 'the game positions it itself, left alone',
        k.box and string.format('%.0f x %.0f cm', k.box.x, k.box.y) or 'unknown'))
    return k
end

local function components(actor, path)
    local list, cls = {}, permanent(path)
    for _, e in ipairs(call(function() return actor:K2_GetComponentsByClass(cls) end) or {}) do
        local c = call(function() return e:get() end)
        if valid(c) then list[#list + 1] = c end
    end
    return list
end

-- The widths of a placed item's model along its own X and Y: its visible static meshes' bounds, in its axes.
local function modelWidths(actor)
    local l = vec(call(function() return actor:K2_GetActorLocation() end))
    local yaw = call(function() return actor:K2_GetActorRotation().Yaw end)
    if not l or type(yaw) ~= 'number' then return nil end
    local ca, sa = math.cos(math.rad(yaw)), math.sin(math.rad(yaw))
    local lo, hi = { x = math.huge, y = math.huge }, { x = -math.huge, y = -math.huge }
    for _, c in ipairs(components(actor, MESH)) do
        local mesh = call(function() return c.StaticMesh end)
        if valid(mesh) and call(function() return c:IsVisible() end) == true then
            local box = call(function() return mesh:GetBoundingBox() end)
            local mn, mx = vec(box and call(function() return box.Min end)), vec(box and call(function() return box.Max end))
            local wl = vec(call(function() return c:K2_GetComponentLocation() end))
            local wyaw = call(function() return c:K2_GetComponentRotation().Yaw end)
            local ws = vec(call(function() return c:K2_GetComponentScale() end))
            if mn and mx and wl and type(wyaw) == 'number' and ws then
                local cc, cs = math.cos(math.rad(wyaw)), math.sin(math.rad(wyaw))
                for _, px in ipairs({ mn.x, mx.x }) do
                    for _, py in ipairs({ mn.y, mx.y }) do
                        local sx, sy = px * ws.x, py * ws.y
                        local dx, dy = wl.x + sx * cc - sy * cs - l.x, wl.y + sx * cs + sy * cc - l.y
                        local ax, ay = dx * ca + dy * sa, -dx * sa + dy * ca
                        lo.x, lo.y = math.min(lo.x, ax), math.min(lo.y, ay)
                        hi.x, hi.y = math.max(hi.x, ax), math.max(hi.y, ay)
                    end
                end
            end
        end
    end
    if lo.x == math.huge then return nil end
    return { x = hi.x - lo.x, y = hi.y - lo.y }
end

-- ---- placed items of the kind near the aim -----------------------------------------------------------------------
-- Skips the preview's own hologram, the brush's hidden copy, dismantled items awaiting garbage collection (still
-- listed and "valid"), the class default, subclasses, and the item being moved (flagged m_bBeingMoved by the game;
-- also skipped by address: the preview actor, the brush's linked item, the build component's moved item).
local function gather(k, aim, skip)
    local items = {}
    for _, a in ipairs(call(function() return FindAllOf(k.name) end) or {}) do
        if valid(a) and identity(a) == k.id and not skip[addressOf(a) or 0]
            and call(function() return a:GetFName():ToString():sub(1, 9) end) ~= 'Default__'
            and call(function() return a.bActorIsBeingDestroyed end) ~= true
            and call(function() return a.m_bBeingMoved end) ~= true
            and call(function() return a.m_bIsHologram end) ~= true
            and call(function() return a.bHidden end) ~= true then
            local l = vec(call(function() return a:K2_GetActorLocation() end))
            local yaw = call(function() return a:K2_GetActorRotation().Yaw end)
            if l and type(yaw) == 'number' and (l.x - aim.x) ^ 2 + (l.y - aim.y) ^ 2 <= GATHER_CM ^ 2 then
                items[#items + 1] = { x = l.x, y = l.y, z = l.z, yaw = yaw }
                if not k.model then k.model = modelWidths(a) end -- once per kind, from a placed one
            end
        end
    end
    k.spacing = snap.spacing(k.model, k.box)
    return items
end

local function refreshItems(k, aim, h, brush, now)
    if not S.dirty and S.gathered and now - S.gatheredAt < GATHER_S
        and (aim.x - S.gathered.x) ^ 2 + (aim.y - S.gathered.y) ^ 2 < REGATHER_CM ^ 2 then return end
    local skip = {}
    local own = call(function() return brush.m_PlaceableBlueprint end)
    if valid(own) then skip[addressOf(own) or 0] = true end
    local moved = call(function() return brush.m_LinkedPlaceable end)
    if valid(moved) then skip[addressOf(moved) or 0] = true end
    local comp = call(function() return h.m_BuildingPlayerCharacterComponent end)
    moved = valid(comp) and call(function() return comp.m_PlaceableBeingMoved end)
    if valid(moved) then skip[addressOf(moved) or 0] = true end
    S.items = gather(k, aim, skip)
    S.gathered, S.gatheredAt, S.dirty = aim, now, false
end

-- ---- line traces -------------------------------------------------------------------------------------------------
local function trace(pawn, from, to, ignore)
    local kismet, hit = permanent(KISMET), {}
    if not kismet then return nil end
    local struck = call(function()
        return kismet:LineTraceSingle(pawn, V(from), V(to), VISIBILITY, false, ignore, 0, hit, true, NO_COLOUR, NO_COLOUR, 0)
    end)
    if struck == true then return hit end
end

-- The point the player looks at (the camera's line of sight, through the preview): { x, y, z, nz (the surface
-- normal's Z), at (the class address of the actor hit) }.
local function sight(pc, pawn, ignore)
    local cam = call(function() return pc.PlayerCameraManager end)
    if not valid(cam) then return nil end
    local from = vec(call(function() return cam:GetCameraLocation() end))
    local turn = call(function() return cam:GetCameraRotation() end)
    local pitch, yaw = call(function() return turn.Pitch end), call(function() return turn.Yaw end)
    if not from or type(pitch) ~= 'number' or type(yaw) ~= 'number' then return nil end
    local p, y = math.rad(pitch), math.rad(yaw)
    local to = { x = from.x + math.cos(p) * math.cos(y) * SIGHT_CM, y = from.y + math.cos(p) * math.sin(y) * SIGHT_CM,
        z = from.z + math.sin(p) * SIGHT_CM }
    local hit = trace(pawn, from, to, ignore)
    local at = hit and vec(call(function() return hit.ImpactPoint end))
    if not at then return nil end
    local normal = vec(call(function() return hit.ImpactNormal end))
    local actor = call(function() return hit.HitObjectHandle.Actor:Get() end)
    at.nz = normal and normal.z or 0
    at.at = identity(actor)
    return at
end

-- The yaw of the building whose tile is under p, or nil. Items in between (a rug, a table) are looked through.
local function buildingUnder(pawn, p, ignore)
    local building = permanent(BUILDING)
    if not building then return nil end
    local skip = { table.unpack(ignore) }
    for _ = 1, 4 do
        local hit = trace(pawn, { x = p.x, y = p.y, z = p.z + 50 }, { x = p.x, y = p.y, z = p.z - DOWN_CM }, skip)
        local actor = hit and call(function() return hit.HitObjectHandle.Actor:Get() end)
        if not valid(actor) then return nil end
        if call(function() return actor:IsA(building) end) == true then
            return call(function() return actor:K2_GetActorRotation().Yaw end)
        end
        skip[#skip + 1] = actor
    end
end

local function gridUnder(pawn, p, ignore, now)
    local g = S.grid
    if not (g.at and now - g.t < GRID_S and (p.x - g.at.x) ^ 2 + (p.y - g.at.y) ^ 2 < GRID_CM ^ 2
        and math.abs(p.z - g.at.z) < GRID_CM) then
        g.at, g.t, g.yaw = p, now, buildingUnder(pawn, p, ignore)
    end
    return g.yaw
end

-- ---- writing to the game's preview -------------------------------------------------------------------------------
-- The game's Alt+wheel step: 45 degrees while this mod turns the preview, the game's own otherwise.
-- The game's value is read once, at start, before any mod changes it: the Elevator steers its own pieces' previews
-- the same way, and two mods each putting back whatever they found could leave 45 behind. While on, 45 is set again
-- whenever something else changed it.
local function alignStep(on)
    local bs = permanent(BUILDING_SETTINGS)
    if not (bs and type(S.ownStep) == 'number') then return end
    if on then
        if call(function() return bs.m_FreeRotateSpeed end) ~= STEP then pcall(function() bs.m_FreeRotateSpeed = STEP end) end
        S.speed = S.ownStep
    elseif S.speed ~= nil then
        local own = S.ownStep
        pcall(function() bs.m_FreeRotateSpeed = own end)
        S.speed = nil
    end
end

-- Takes this mod's share out of the game's position offset, axis by axis. An axis no longer at what this mod last
-- wrote was reset by the game (a new preview: nothing of ours left in it) or written since by another mod, which then
-- steers that axis itself (the Elevator steers X and Y of its consoles' previews to their spot). 0.3.3 compared the
-- whole offset: once the Elevator had written X and Y, this mod's height stayed in, and its console sank (2026-12-02).
local function release(h)
    local pos = S.pos
    if pos.wrote then
        local t = call(function() return h.m_FreeTranslate end)
        local cur = vec(t)
        if cur then
            local back, changed = { x = cur.x, y = cur.y, z = cur.z }, false
            for _, a in ipairs({ 'x', 'y', 'z' }) do
                if math.abs(cur[a] - pos.wrote[a]) < 0.01 and pos.ours[a] ~= 0 then
                    back[a], changed = cur[a] - pos.ours[a], true
                end
            end
            if changed then pcall(function() t.X, t.Y, t.Z = back.x, back.y, back.z end) end
        end
    end
    pos.ours, pos.wrote, pos.brush = ZERO, nil, nil
end

-- The side being stepped out (snap.judge), while the game has not answered yet: { side, spot }.
local function stopTrying()
    if S.trying then snap.abandon(S.trying.side) end
    S.trying = nil
end

local function letGo(h)
    release(h)
    alignStep(false)
    stopTrying()
    S.rot.written, S.spot, S.settled = nil, nil, 0
end

-- Whether the game's overlap check applies to the kind now (No Placement Block switches it off and on).
local function overlapChecked(k, now)
    if k.rulesAt and now - k.rulesAt < RULES_S then return k.rules end
    k.rulesAt = now
    local check = permanent(OVERLAP_CHECK)
    local row = k.row and placeableRow(k.row)
    local list = row and call(function() return row.m_CanBePlacedFunctions end)
    local found = true -- unknown: the game's own rules
    if check and list then
        found = false
        local at = addressOf(check)
        for i = 1, call(function() return list:GetArrayNum() end) or 0 do
            local c = call(function() return list[i] end)
            if valid(c) and addressOf(c) == at then found = true break end
        end
    end
    if k.rules ~= nil and k.rules ~= found then
        log(k.name .. (found and ': the game checks overlaps again' or ': the game no longer checks overlaps (No Placement Block?): snapping flush'))
    end
    k.rules = found
    return found
end

-- What blocks the spot, when it is not an item of the kind: its class name, or nil.
local function blockerAt(pawn, k, spot, ignore)
    local kismet, box = permanent(KISMET), k.pbox
    if not (kismet and box) then return nil end
    local r = math.rad(spot.yaw)
    local c = { x = spot.x + box.off.x * math.cos(r) - box.off.y * math.sin(r),
        y = spot.y + box.off.x * math.sin(r) + box.off.y * math.cos(r), z = spot.z + box.off.z }
    local hits = {}
    local half = { X = math.max(1, box.ext.x - 2), Y = math.max(1, box.ext.y - 2), Z = math.max(1, box.ext.z - 2) }
    call(function()
        return kismet:BoxTraceMultiForObjects(pawn, V(c), { X = c.x, Y = c.y, Z = c.z + 0.1 }, half,
            { Pitch = 0, Yaw = spot.yaw + box.yaw, Roll = 0 }, ALL_TYPES, false, ignore, 0, hits, true, NO_COLOUR, NO_COLOUR, 0)
    end)
    for _, e in ipairs(hits) do
        local hit = call(function() return e:get() end) or e
        local part = call(function() return hit.Component:Get() end)
        if valid(part) and call(function() return part:GetCollisionResponseToChannel(PAWN_CHANNEL) end) == BLOCK then
            local actor = call(function() return hit.HitObjectHandle.Actor:Get() end)
            local cls = valid(actor) and call(function() return actor:GetClass() end)
            if identity(actor) ~= k.id then
                return valid(cls) and call(function() return cls:GetFName():ToString() end) or 'something'
            end
        end
    end
end

-- The game's placement verdict, from the build indicator's events (hooked once their Blueprint is loaded: tried while
-- a preview is out, at most every 5 s). Fresh means set within the last 0.1 s.
local function hookVerdict(now)
    local v = S.verdict
    if v.hooked or now < v.nextTry then return end
    v.nextTry = now + 5
    local ok = pcall(RegisterHook, INDICATOR .. 'ShowCanPlaceIndicator', function(_, can)
        v.can, v.t = call(function() return can:get() end), os.clock()
    end)
    if not ok then return end
    pcall(RegisterHook, INDICATOR .. 'SetBlockedReason', function(_, reason)
        v.reason = call(function() return reason:get():ToString() end) or ''
    end)
    v.hooked = true
    log('reading the game\'s placement verdict: a snapped spot it refuses is moved out until it accepts it')
end

local function verdictNow(now)
    local v = S.verdict
    if now - v.t < 0.1 and type(v.can) == 'boolean' then return v.can end
end

local SIDE_NAMES = { 'front', 'back', 'left', 'right' }

-- Judges the spot the preview has settled on with the game's verdict (snap.judge). Returns the spot, or nil when the
-- game will not take it here (it is then skipped until the aim moves away). The side only steps out when nothing but
-- items of the kind stands in the spot: a wall, another item or the player in the way says nothing about spacing.
local function judge(k, spot, p, now, pawn, ignore)
    if math.sqrt((p.x - spot.x) ^ 2 + (p.y - spot.y) ^ 2) > 1 or math.abs(p.z - spot.z) > 2 then
        S.settled = 0
        return spot
    end
    S.settled = S.settled + 1
    if S.settled < 2 then return spot end
    local side = k.sides[spot.side]
    local verdict = verdictNow(now)
    if verdict == false then
        local other = blockerAt(pawn, k, spot, ignore)
        if other then
            stopTrying()
            S.refused[#S.refused + 1] = spot
            log(string.format('%s: the game refuses that spot (%s) and a %s is in it: placing freely there', k.name,
                S.verdict.reason, other))
            return nil
        end
    end
    local result = snap.judge(side, verdict, spot.side <= 2 and k.spacing.x or k.spacing.y)
    if result == 'step' then
        S.settled, S.trying = 0, { side = side, spot = spot }
        log(string.format('%s: the game refuses it %.0f cm beside (%s): trying %.0f cm out on its %s', k.name,
            (spot.side <= 2 and k.spacing.x or k.spacing.y) + side.extra - snap.STEP_OUT, S.verdict.reason,
            snap.STEP_OUT, SIDE_NAMES[spot.side]))
    elseif result == 'skip' then
        S.trying = nil
        S.refused[#S.refused + 1] = spot
        log(string.format('%s: the game refuses that spot (%s): placing freely there', k.name, S.verdict.reason))
        return nil
    elseif result == 'ok' then
        S.trying = nil
        if side.told ~= side.extra then
            side.told = side.extra
            if side.extra > 0 then
                log(string.format('%s: the game accepts it %.0f cm out on its %s', k.name, side.extra, SIDE_NAMES[spot.side]))
            end
        end
    end
    return spot
end

-- Refused spots the aim has left (by twice the snap distance) are tried again.
local function forgetRefused(aim)
    if #S.refused == 0 then return end
    local keep, reach = {}, 2 * cfg.reach
    for _, r in ipairs(S.refused) do
        if aim and (aim.x - r.x) ^ 2 + (aim.y - r.y) ^ 2 <= reach ^ 2 then keep[#keep + 1] = r end
    end
    S.refused = keep
end

local function freeHeld(pc)
    cfg.fkey = cfg.fkey or { KeyName = FName(cfg.key) }
    return call(function() return pc:IsInputKeyDown(cfg.fkey) end) == true
end

-- ---- one pass per frame ------------------------------------------------------------------------------------------
local function pass(now)
    local h = handler(now)
    if not h then return end
    local brush, preview = placeablePreview(h)
    if not brush then
        letGo(h)
        S.handlerPath, S.kind, S.dirty = nil, nil, true
        return
    end
    S.handlerPath = S.handlerPath or pathOf(h)
    -- another mod steers this preview (the Elevator, for its consoles): stand down
    local claimed = call(function() return ModRef:GetSharedVariable(CLAIM) end)
    if claimed and claimed ~= 0 and claimed == addressOf(brush) then return letGo(h) end
    local k = kindOf(preview)
    if k ~= S.kind then
        stopTrying()
        S.refused, S.settled, S.spot = {}, 0, nil
    end
    S.kind = k
    local pawn = call(function() return h:GetOwner() end)
    local pc = valid(pawn) and call(function() return pawn.Controller end)
    if not (k and k.allowed and valid(pc) and (cfg.rotation or cfg.same)) or freeHeld(pc) then return letGo(h) end
    local p = vec(call(function() return brush:K2_GetActorLocation() end))
    local rot = call(function() return h.m_FreeRotation end)
    local f = call(function() return rot.Yaw end)
    if not p or type(f) ~= 'number' then return letGo(h) end
    local ignore = { brush, preview }

    -- 1. beside a placed item of the kind, picked by where the player looks. Only with the crosshair on a floor: the
    --    game judges the surface under the crosshair, so on another item (its side, its top) the preview is the game's.
    local spot = nil
    if cfg.same then
        hookVerdict(now)
        local aim = sight(pc, pawn, ignore)
        forgetRefused(aim)
        if aim and aim.nz >= FLOOR_NZ and aim.at ~= k.id then
            refreshItems(k, aim, h, brush, now)
            if k.spacing then
                local checked = overlapChecked(k, now)
                local extra = checked and { k.sides[1].extra, k.sides[2].extra, k.sides[3].extra, k.sides[4].extra } or nil
                if not checked then stopTrying() end
                spot = snap.choose(aim, S.items, k.spacing, cfg.reach, S.spot, extra, S.refused)
                if spot and not snap.sameSpot(spot, S.spot) then S.settled = 0 end
                if S.trying and not snap.sameSpot(spot, S.trying.spot) then stopTrying() end
                if spot and checked then spot = judge(k, spot, p, now, pawn, ignore) end
            end
        end
    end
    if (spot == nil) ~= (S.spot == nil) then
        log(spot and string.format('%s: snapped beside one of its kind (%.1f x %.1f cm apart)', k.name, k.spacing.x,
            k.spacing.y) or (k.name .. ': free of the same-item snap'))
    end
    S.spot = spot

    -- 2. the angle: that item's, or the 45-degree step of the grid under the preview nearest to the player's own
    local grid = (spot == nil and cfg.rotation) and gridUnder(pawn, p, ignore, now) or nil
    local intent = snap.follow(S.rot, f)
    local want = spot and spot.yaw or (grid and snap.roundYaw(intent, grid)) or nil
    if want and math.abs(snap.diff(f, want)) > 0.01 and not pcall(function() rot.Yaw = want end) then want = nil end
    S.rot.written = want
    alignStep(want ~= nil)

    -- 3. the position: onto the spot, or this mod's share of the offset out again
    if not spot then return release(h) end
    local t = call(function() return h.m_FreeTranslate end)
    local cur = vec(t)
    if not cur then return end
    local id = addressOf(brush)
    if S.pos.brush ~= id then S.pos.ours, S.pos.brush = ZERO, id end -- a new preview starts from the game's own offset
    local d = snap.steer(p, spot)
    local nextT = add(cur, d)
    if pcall(function() t.X, t.Y, t.Z = nextT.x, nextT.y, nextT.z end) then
        S.pos.ours, S.pos.wrote = add(S.pos.ours, d), nextT
    end
end

-- A placeable was built: the list of placed items is stale, and the log says where it went.
local function onPlaced(_, param)
    S.dirty = true
    local placed = call(function() return param:get() end)
    if not valid(placed) then return end
    local l = vec(call(function() return placed:K2_GetActorLocation() end))
    local yaw = call(function() return placed:K2_GetActorRotation().Yaw end)
    if not l or type(yaw) ~= 'number' then return end
    local how = S.spot and 'beside one of its kind' or (S.rot.written and S.grid.yaw)
        and string.format('on a 45-degree step of grid %.0f', S.grid.yaw) or 'free'
    log(string.format('built %s at %.1f, %.1f, %.1f, yaw %.1f (%s)', call(function() return placed:GetClass():GetFName():ToString() end) or '?',
        l.x, l.y, l.z, yaw, how))
end

-- ---- start -------------------------------------------------------------------------------------------------------
local about = manifest()
-- mod.ini changed (the NBS Settings menu or Mod Settings wrote it): read it again and apply it.
local function applySettings()
    loadSettings()
    -- a reset by hand: the distances learned for each kind's sides are forgotten
    stopTrying()
    for _, k in pairs(S.kinds) do k.sides = { { extra = 0 }, { extra = 0 }, { extra = 0 }, { extra = 0 } } end
    log('settings applied: ' .. settingsText())
    return true
end
local menu = NBS.new({
    id = 'PlacementSnap', name = 'Placement Snap', version = about.version, author = about.author,
    folder = ROOT:match('([^/]+)$'), ini = 'mod.ini', onApply = applySettings,
})
-- Mod Settings (NckDotCom's menu), when installed: same file, same apply.
pcall(function() dofile(ROOT .. '/Scripts/mod_settings_link.lua').start({ id = 'PlacementSnap', root = ROOT, log = log,
    onApply = applySettings }) end)

local hooked = pcall(RegisterHook, PLACED, onPlaced)
do -- the game's own Alt+wheel step, before anything changes it (alignStep)
    local bs = permanent(BUILDING_SETTINGS)
    S.ownStep = bs and call(function() return bs.m_FreeRotateSpeed end)
end
pcall(menu.status, menu, 'on', '')

local lastError, errors, linkFailed = nil, 0, false
LoopInGameThreadWithDelay(1, function()
    local now = os.clock()
    local ok, err = pcall(pass, now)
    if not ok then
        errors = errors + 1
        if err ~= lastError or errors % 600 == 1 then
            log('error (' .. errors .. '): ' .. tostring(err))
            pcall(menu.warn, menu, tostring(err))
        end
        lastError = err
    end
    if now >= S.nextMenu then
        S.nextMenu = now + MENU_S
        local linked, why = pcall(menu.step, menu)
        if not linked and not linkFailed then
            linkFailed = true
            log('NBS Settings link error: ' .. tostring(why))
        end
    end
end)

log(string.format('ready (%s): %s; placement hook %s', about.version, settingsText(), hooked and 'on' or 'OFF'))
