-- Portals (single-player), first piece: the Portal Pillar. A pillar is a placeable of its own (WiseCore/pieces.lua), so this mod
-- decides where it may stand: on one of the 5 spots of a floor tile (its 4 corners and its middle) or one storey above another
-- pillar, always upright. Everywhere else the game refuses it.
--
-- How (measured in game, 2026-12-11; Portals/research/PLAN.md):
-- - The game's own check for a placeable ("not enough support") refuses a pillar on top of a pillar, and its overlap checks
--   refuse most places. The piece has `placementGate` (WiseCore): while this mod holds the shared variable
--   WiseCore.PlacementGate.WC_PortalPillar at 1, WiseCore swaps the row's check for "inside your base" only (the technique of
--   the No Placement Block mod), and the game re-reads it every frame. With the gate open the game says yes to anything, so
--   the gate is open ONLY while the preview stands on a spot this mod accepts (Scripts/spots.lua decide): a floor under it,
--   nothing in its way, upright. Any doubt, any error, any other preview: closed.
-- - The preview is steered as the Elevator's and Placement Snap's: the player's build handler
--   (pawn.m_DuneBuildSystemComponent.m_BrushHandler) keeps the angle (m_FreeRotation) and a world offset to the game's own spot
--   (m_FreeTranslate); the preview glides there. The spot is picked by where the camera looks, so the gliding preview never
--   feeds back into the choice. PreviewSteeredBy tells Placement Snap to leave the preview alone.
-- - The floor under a spot is a line trace straight down (shared building_grid.lua): the first thing it hits must be a building
--   piece, flat. Something else there (a chest, a table, the player) means no spot. What stands in the way of the pillar's box
--   is listed by a box sweep (as Placement Snap does); building pieces (walls, floors) do not count: the game's own columns
--   stand in wall corners too.
-- - With no spot the preview is held 1.5 m over the game's own spot and the gate stays shut: the game's own check then refuses
--   it ("not enough support"), so a pillar goes only where this mod has a spot.
-- Cost: with no pillar preview out, a player lookup 4 times a second. With one, per frame a few field reads and writes and two
-- or three line traces, and the pillars placed are listed once a second.
--
-- RULE: check valid(o) before using any object from a property or a lookup (a UFunction call on a null object raises a Lua
-- error, but UE4SS's own methods dereference it and crash the game, and pcall cannot catch that).
local TAG = '[Portals] '
local ROOT = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/Scripts/[^/]+$')
-- DEBUG build only: Scripts/trail.lua (source: tools/trail.lua; the release zip never has it) writes every call this mod makes into the game to
-- trail_a.txt / trail_b.txt in this folder, so the last line after a crash names the call. It must run before anything else registers a callback.
do
    local f = io.open(ROOT .. '/Scripts/trail.lua', 'r')
    if f then
        f:close()
        local ok, err = pcall(function() dofile(ROOT .. '/Scripts/trail.lua')({ dir = ROOT }) end)
        print(ok and (TAG .. 'DEBUG build: every call into the game is written to ' .. ROOT .. '/trail_a.txt and trail_b.txt\n') or (TAG .. 'DEBUG build: trail.lua failed: ' .. tostring(err) .. '\n'))
    end
end
local spots = dofile(ROOT .. '/Scripts/spots.lua')
-- The shared Lua files (building_grid, native, settings_upgrade, mod_settings_link, prompt_title) are WiseCore's: Scripts/shared, found by
-- NativeSharedFolder (WiseCore 1.1.2 or newer). Without them nothing here can work (the helper, the floors), so the mod says so and stops.
local gridLoaded, grid = pcall(function() return dofile(NativeSharedFolder() .. '/building_grid.lua') end)
if not gridLoaded then
    print(TAG .. 'not started: WiseCore\'s shared Lua files are not available (' .. tostring(grid) .. '): is WiseCore installed and up to date?\n')
    return
end
local placed = dofile(ROOT .. '/Scripts/placed.lua')
local consoles = dofile(ROOT .. '/Scripts/consoles.lua')

local PILLAR = 'WC_PortalPillar'
local ARC = 'WC_PortalArc'
-- The two pieces this mod places: its row, WiseCore's gate variable, the box that must be clear (the same as WiseCore/pieces.lua; for an
-- arc the box is in the arc's own frame: its length along x, its top face at z = 0, as high as the pillars' top), and the sheath (world scale; foot = how far under
-- the piece's own foot the mesh starts, along its length: the hologram's circuit lines run from 177 to 1069 of its 1175 cm, so they cover
-- the pillar's 0 to 384 and the arc's 0 to 512, with 3 cm over at each end).
local PIECES = {
    pillar = { row = PILLAR, gate = 'WiseCore.PlacementGate.' .. PILLAR, box = { off = { 0, 0, 200 }, ext = { 55, 55, 185 } },
        sheath = { scale = { 0.34, 0.34, 0.437 }, foot = -80 } },
    arc = { row = ARC, gate = 'WiseCore.PlacementGate.' .. ARC, box = { off = { 0, 0, -53 }, ext = { 256, 60, 59 } },
        sheath = { scale = { 0.34, 0.34, 0.581 }, foot = -105.8 } },
}
local function kindOfRow(row) if row == PILLAR then return 'pillar' elseif row == ARC then return 'arc' end end
local function aKind(kind) return kind == 'arc' and 'an arc' or 'a pillar' end -- for the log
local CLAIM = 'PreviewSteeredBy'                   -- Placement Snap stands down for the preview this holds the address of
local PLACEABLE_BRUSH = '/Script/DuneSandbox.PlaceableBrush'
local KISMET = '/Script/Engine.Default__KismetSystemLibrary'
local PLACED = '/Script/DuneSandbox.BuildingPlayerCharacterComponent:OnPlaceableSpawned'
local LOOK_MS = 250                                -- a pillar preview is looked for this often
local SIGHT_CM = 3000                              -- the camera's line of sight is followed this far
local FLOOR_NZ = 0.7                               -- a surface whose normal points at least this much up is a floor
local SEAM_CM, FLAT_NZ = 30, 0.98                  -- a hit that is not a floor: the floor is looked for this far over and under it, and is flat from this normal
local SEAM_OFFSETS = { { 0, 0 }, { 6, 0 }, { -6, 0 }, { 0, 6 }, { 0, -6 } } -- where the floor and its tile are looked for at a seam (cm from the hit)
local FLOOR_ABOVE, FLOOR_BELOW = 30, 300           -- the floor is looked for from this far over the spot's height to this far under
local HOVER_CM = 150                               -- with no spot the preview is held this far over the game's own spot: in mid-air the game refuses it
local LIST_S = 1                                   -- placed pillars are listed again this often while a preview is out
local VISIBILITY = 0                               -- TraceTypeQuery1
local NO_COLOUR = { R = 0, G = 0, B = 0, A = 0 }
local PAWN_CHANNEL, BLOCK = 2, 2                   -- ECC_Pawn, ECR_Block
local ALL_TYPES = {}
for i = 0, 31 do ALL_TYPES[#ALL_TYPES + 1] = i end
local STATIC_MESH_COMPONENT = '/Script/Engine.StaticMeshComponent'
local TABLE_CLASS = 'BP_BasicTable_Placeable_C'     -- the pillar's class (WiseCore pieces share their base's)
local COLUMN_NAME = 'SM_Env_Ecolab_Conan_Arch_Int_Column_Stone_Medium_02'
local SHEATH_MESH = '/Game/DLC/B1C2/Environment/Ecolabs/Architecture/Interior/Column_Sheathe_01/Meshes/SM_DLC_B1C2_Env_Ecolab_Col_Sheathe_01.SM_DLC_B1C2_Env_Ecolab_Col_Sheathe_01'
local SHEATH_NAME = 'SM_DLC_B1C2_Env_Ecolab_Col_Sheathe_01'
local SHEATH_TRIES = 30                            -- how many passes look for the preview's column to give it the sheath before giving up
local SHEATH_SCAN_S = 3                            -- placed pillars are looked at for a missing sheath this often
local IDENTITY = { Translation = { X = 0, Y = 0, Z = 0 }, Rotation = { X = 0, Y = 0, Z = 0, W = 1 }, Scale3D = { X = 1, Y = 1, Z = 1 } }
local NO_TURN = { Pitch = 0, Yaw = 0, Roll = 0 }
local OFFSET_MAX = 6000                            -- the handler's offset never goes past this (cm): a runaway estimate is not written
local TRACE_SPOTS, TRACE_FRAMES = 3, 30                -- the first spots of each kind log this many frames of how the preview moves
local DETAIL_S = 1                                  -- the numbers behind a refusal are logged this often while it lasts
local TOLD_MAX = 400                               -- log lines about spots and the gate, at most

local function log(text) print(TAG .. text .. '\n') end
local function call(f) local ok, v = pcall(f) if ok then return v end end
local function valid(o)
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
local function addressOf(o) return call(function() return o:GetAddress() end) end

-- Class objects and class defaults: the engine never frees them, so they are found once and kept.
local fixed = {}
local function permanent(path)
    if fixed[path] then return fixed[path] end
    local o = call(function() return StaticFindObject(path) end)
    if valid(o) then fixed[path] = o return o end
end

local function manifest()
    local f = io.open(ROOT .. '/mod.json', 'r')
    local text = f and f:read('a') or ''
    if f then f:close() end
    return { version = text:match('"version"%s*:%s*"([^"]*)"') or '?' }
end

-- ---- state ------------------------------------------------------------------------------------------------------
-- path: the build handler's path while a pillar preview is out. gate: what the shared variable holds (0 or 1). claimed: the
-- address of the preview claimed for Placement Snap. brush: the address of the preview this mod steers; base: the game's own
-- offset when it took the preview (put back when it lets go, unless the game changed it since); wrote: the offset as last
-- written; model: the glide model of spots.lua (the game's own spot, worked out from the last frames). pillars: the placed
-- ones, as numbers, listed at listedAt. decide: spots.newState(). seen/told: for the log. traces/traced: for the trace lines.
local S = {
    path = nil, running = false, gate = 0, claimed = 0,
    brush = nil, base = nil, wrote = nil, model = nil,
    pillars = {}, arcs = {}, kind = nil, turns = 0, wroteYaw = nil, lodAt = -1e9, listedAt = -1e9, dirty = true, spot = nil,
    decide = spots.newState(), told = 0, lastKey = nil, frames = 0, lastWhy = nil, rotTold = false,
    traces = {}, traced = 0, detailAt = -1e9, regime = nil, regimeAt = -1e9,
}

local function say(text)
    if S.told < TOLD_MAX then
        S.told = S.told + 1
        log(text)
        if S.told == TOLD_MAX then log('(no more lines about spots: the log is long enough)') end
    end
end

-- The shared variable WiseCore follows; written only when it changes.
local function setGate(open)
    local v = open and 1 or 0
    local gate = S.kind and PIECES[S.kind].gate
    if gate and v ~= S.gate and pcall(function() ModRef:SetSharedVariable(gate, v) end) then S.gate = v end
end

-- Tells Placement Snap which preview this mod steers (0: none).
local function claim(brush)
    local at = brush and addressOf(brush) or 0
    if at ~= S.claimed and pcall(function() ModRef:SetSharedVariable(CLAIM, at) end) then S.claimed = at end
end

-- ---- the game's side ---------------------------------------------------------------------------------------------
local function lookForHandler()
    local pc = call(function() return FindFirstOf('DunePlayerController') end)
    local pawn = valid(pc) and call(function() return pc.Pawn end)
    local comp = valid(pawn) and call(function() return pawn.m_DuneBuildSystemComponent end)
    local h = valid(comp) and call(function() return comp.m_BrushHandler end)
    if valid(h) then return h end
end

-- The pillar or arc being previewed: its brush, its preview actor and its kind ('pillar' or 'arc'); nil for anything else.
local function piecePreview(h)
    local brush = call(function() return h.m_BuildableBrush end)
    if not valid(brush) then return nil end
    local placeable = permanent(PLACEABLE_BRUSH)
    if not placeable or call(function() return brush:IsA(placeable) end) ~= true then return nil end
    local preview = call(function() return brush.m_PlaceableBlueprint end)
    if not valid(preview) then return nil end
    -- WiseCore pieces share their base's class: the row tells which piece this is
    local kind = kindOfRow(call(function() return preview.m_BuildingType.Name:ToString() end))
    if kind then return brush, preview, kind end
end

-- The pillars and the arcs placed: { x, y, z (a pillar's foot; an arc's top face), yaw }, without the build preview, the hologram and
-- what is being dismantled.
local function listPillars(preview, now)
    if not S.dirty and now - S.listedAt < LIST_S then return end
    S.dirty, S.listedAt = false, now
    local pillars, arcs = placed.list({ addressOf(preview), S.brush }, call(function() return preview:GetClass():GetFName():ToString() end))
    if #pillars ~= #S.pillars then say('pillars standing: ' .. #pillars) end
    if #arcs ~= #S.arcs then say('arcs standing: ' .. #arcs) end
    S.pillars, S.arcs = pillars, arcs
end

local function trace(pawn, from, to, ignore)
    local kismet, hit = permanent(KISMET), {}
    if not kismet then return nil end
    local struck = call(function()
        return kismet:LineTraceSingle(pawn, V(from), V(to), VISIBILITY, false, ignore, 0, hit, true, NO_COLOUR, NO_COLOUR, 0)
    end)
    if struck == true then return hit end
end

-- The class name of the actor a trace hit, for the log.
local function hitName(hit)
    local actor = call(function() return hit.HitObjectHandle.Actor:Get() end)
    local cls = valid(actor) and call(function() return actor:GetClass() end)
    return valid(cls) and call(function() return cls:GetFName():ToString() end) or '?'
end

-- What the player's camera sees: { ray = { x, y, z, dx, dy, dz }, reach (how far to the first thing hit), hit (that point), aim (the
-- point, when it is a floor: { x, y, z }), why (a word for the log when there is no aim) }, or nil.
-- A hit on the seam between two floor tiles (or a bevelled edge) reads as a side, not a floor: the floor straight under it is the aim
-- (the user, 2026-12-11: aimed at the exact junction of four tiles, the pillar was refused; anything nearby was fine).
local function look(pc, pawn, ignore, named)
    local cam = call(function() return pc.PlayerCameraManager end)
    if not valid(cam) then return nil end
    local from = vec(call(function() return cam:GetCameraLocation() end))
    local turn = call(function() return cam:GetCameraRotation() end)
    local pitch, yaw = call(function() return turn.Pitch end), call(function() return turn.Yaw end)
    if not from or type(pitch) ~= 'number' or type(yaw) ~= 'number' then return nil end
    local p, y = math.rad(pitch), math.rad(yaw)
    local d = { x = math.cos(p) * math.cos(y), y = math.cos(p) * math.sin(y), z = math.sin(p) }
    local view = { ray = { x = from.x, y = from.y, z = from.z, dx = d.x, dy = d.y, dz = d.z }, reach = SIGHT_CM }
    local hit = trace(pawn, from, { x = from.x + d.x * SIGHT_CM, y = from.y + d.y * SIGHT_CM, z = from.z + d.z * SIGHT_CM }, ignore)
    local at = hit and vec(call(function() return hit.ImpactPoint end))
    local normal = hit and vec(call(function() return hit.ImpactNormal end))
    if not at then view.why = 'nothing within reach' end
    if at then
        view.hit = at
        view.reach = math.sqrt((at.x - from.x) ^ 2 + (at.y - from.y) ^ 2 + (at.z - from.z) ^ 2)
        if named then view.hitName = hitName(hit) end
        if normal and normal.z >= FLOOR_NZ then
            view.aim = at
        else
            local f
            for _, o in ipairs(SEAM_OFFSETS) do
                f = grid.floorAt({ x = at.x + o[1], y = at.y + o[2], z = at.z }, pawn, ignore, SEAM_CM, SEAM_CM)
                if f and f.nz >= FLAT_NZ then break end
                f = nil
            end
            if f then
                view.aim = { x = at.x, y = at.y, z = f.z }
                view.seam = true
            else
                view.why = 'aimed at ' .. hitName(hit) .. ', not a floor'
                view.detail = string.format('normal z %.2f', normal and normal.z or 0)
            end
        end
    end
    return view
end

-- Is the actor one of this mod's pieces that the piece at spot (an arc or a pillar) is joined to, so that they overlap on purpose?
--   an arc:    a pillar standing at either end of it (it sits in the pillar's top, axis to axis) or an arc with an end at one of its ends (the arc
--              it goes on from, or turns away from, and the others at that corner);
--   a pillar:  an arc with an end at its axis (the arc was built first and the pillar goes under its end).
-- Every other piece of this mod in the box is in the way, like anything else: a pillar standing in the middle of an arc's span, an arc crossing it.
local END_NEAR = 70 -- cm: how close an end of the other piece must be to an end of the new piece
local function joinsEnd(actor, spot, kind)
    local other = kindOfRow(call(function() return actor.m_BuildingType.Name:ToString() end))
    if not other or (kind == 'pillar' and other ~= 'arc') then return false end
    local l = vec(call(function() return actor:K2_GetActorLocation() end))
    if not l then return false end
    local function ends(at, yawDeg)
        local r = math.rad(yawDeg)
        return { { x = at.x + math.cos(r) * 256, y = at.y + math.sin(r) * 256 }, { x = at.x - math.cos(r) * 256, y = at.y - math.sin(r) * 256 } }
    end
    local mine, theirs = { { x = spot.x, y = spot.y } }, { { x = l.x, y = l.y } }
    if kind == 'arc' then mine = ends(spot, spot.yaw) end
    if other == 'arc' then
        local yaw = call(function() return actor:K2_GetActorRotation().Yaw end)
        if type(yaw) ~= 'number' then return false end
        theirs = ends(l, yaw)
    end
    for _, a in ipairs(mine) do
        for _, b in ipairs(theirs) do
            if (a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 <= END_NEAR ^ 2 then return true end
        end
    end
    return false
end

-- What stands in the pillar's box at spot, or nil: the class name of the first thing that blocks the player. Building pieces
-- do not count (the game's own columns stand in wall corners too).
local function blockerAt(pawn, spot, ignore, kind)
    local kismet = permanent(KISMET)
    local buildingClass = permanent('/Script/DuneSandbox.BuildingBase')
    if not (kismet and buildingClass) then return nil end
    local BOX = PIECES[kind or 'pillar'].box
    local r = math.rad(spot.yaw)
    local c = { x = spot.x + BOX.off[1] * math.cos(r) - BOX.off[2] * math.sin(r),
        y = spot.y + BOX.off[1] * math.sin(r) + BOX.off[2] * math.cos(r), z = spot.z + BOX.off[3] }
    local hits = {}
    local half = { X = BOX.ext[1] - 2, Y = BOX.ext[2] - 2, Z = BOX.ext[3] - 2 }
    call(function()
        return kismet:BoxTraceMultiForObjects(pawn, V(c), { X = c.x, Y = c.y, Z = c.z + 0.1 }, half,
            { Pitch = 0, Yaw = spot.yaw, Roll = 0 }, ALL_TYPES, false, ignore, 0, hits, true, NO_COLOUR, NO_COLOUR, 0)
    end)
    for _, e in ipairs(hits) do
        local hit = call(function() return e:get() end) or e
        local part = call(function() return hit.Component:Get() end)
        if valid(part) and call(function() return part:GetCollisionResponseToChannel(PAWN_CHANNEL) end) == BLOCK then
            local actor = call(function() return hit.HitObjectHandle.Actor:Get() end)
            if valid(actor) and call(function() return actor:IsA(buildingClass) end) ~= true and not joinsEnd(actor, spot, kind) then
                local cls = call(function() return actor:GetClass() end)
                return valid(cls) and call(function() return cls:GetFName():ToString() end) or 'something'
            end
        end
    end
end

-- ---- steering -----------------------------------------------------------------------------------------------------
-- Puts the game's own offset back, unless the game changed it since (a new preview resets it, the player's Ctrl+wheel moves it).
local function release(h)
    if S.wrote and S.base and h then
        local t = call(function() return h.m_FreeTranslate end)
        local cur = vec(t)
        if cur and math.abs(cur.x - S.wrote.x) < 0.01 and math.abs(cur.y - S.wrote.y) < 0.01 and math.abs(cur.z - S.wrote.z) < 0.01 then
            pcall(function() t.X, t.Y, t.Z = S.base.x, S.base.y, S.base.z end)
        end
    end
    S.base, S.wrote, S.brush, S.model = nil, nil, nil, nil
end

-- No spot (or no pillar preview): the preview is the game's again, and the gate is shut.
local function letGo(h, brush)
    setGate(false)
    release(h)
    claim(brush)
    S.lastKey = nil
end

-- The handler's offset this mod writes (t: the handler's m_FreeTranslate struct, v: { x, y, z }); false if the write failed.
local function put(t, v)
    for _, c in ipairs({ v.x, v.y, v.z }) do
        if c ~= c or math.abs(c) > OFFSET_MAX then -- NaN or absurd: never written (a NaN in the offset left the preview NaN until it was taken out)
            if not S.nanTold then S.nanTold = true log(string.format('refused an offset of %s, %s, %s', tostring(v.x), tostring(v.y), tostring(v.z))) end
            return false
        end
    end
    if not pcall(function() t.X, t.Y, t.Z = v.x, v.y, v.z end) then return false end
    S.wrote = { x = v.x, y = v.y, z = v.z }
    return true
end

-- Takes the preview over: remembers the game's own offset (base) and starts a model of the glide, once for each preview.
local function adopt(brush, at)
    local id = addressOf(brush)
    if S.brush ~= id then S.brush, S.base, S.model, S.wrote = id, at, spots.newModel(), nil end
end

-- No spot: the preview is held HOVER_CM over the game's own spot, so the game's own check, which this mod leaves shut, refuses it for
-- lack of support. Anywhere a pillar may not stand, it cannot be built.
local function hover(h, brush, p, hit)
    setGate(false)
    claim(brush)
    local t = call(function() return h.m_FreeTranslate end)
    local at = vec(t)
    if not at then return end
    adopt(brush, at)
    spots.watch(S.model, p, at, hit) -- the model keeps up, so the next spot is steered to from the true game spot
    put(t, { x = S.base.x, y = S.base.y, z = S.base.z + HOVER_CM })
end

-- The floor tile under a point, or at a few cm round it: the exact corner where four tiles meet is a gap, and a line straight down
-- there falls through (measured 2026-12-11: no hit at the corner and 3 cm toward the next tile, a floor 8 cm off). Any of the four
-- tiles will do: they all have the corner.
local function tileAt(aim, pawn, ignore)
    for _, o in ipairs(SEAM_OFFSETS) do
        local frame = grid.grid({ x = aim.x + o[1], y = aim.y + o[2], z = aim.z }, pawn, ignore)
        if frame then return frame end
    end
end

-- ---- the sheath: a second mesh on each pillar -------------------------------------------------------------------
-- A WiseCore piece shows one mesh; the Elevator's buttons and the crane's arm are components the mod adds to the placed actor (they are
-- not saved: a scan adds them again after every load). The sheath, the Ecolab's hologram column, wraps the stone column. No collision
-- and no shadow: it is only to look at.
local function meshNameOf(c)
    local mesh = call(function() return c.StaticMesh end)
    return valid(mesh) and call(function() return mesh:GetFName():ToString() end) or nil
end

-- Puts the sheath component c (a child of the column component parent) where the kind wants it. The parent is turned and scaled by its
-- piece's model, and the sheath goes with it: its own scale is what is left over.
local function placeSheath(c, parent, kind)
    local want = PIECES[kind or 'pillar'].sheath
    local ps = call(function() return parent:K2_GetComponentScale() end)
    local sx, sy, sz = tonumber(tostring(ps and call(function() return ps.X end))), tonumber(tostring(ps and call(function() return ps.Y end))),
        tonumber(tostring(ps and call(function() return ps.Z end)))
    if not (sx and sy and sz and sx > 0.01 and sy > 0.01 and sz > 0.01) then sx, sy, sz = 1.1, 1.1, kind == 'arc' and 1.0041 or 0.753 end
    call(function() c:K2_SetRelativeLocationAndRotation({ X = 0, Y = 0, Z = want.foot / sz }, NO_TURN, false, {}, false) end)
    call(function() c:SetRelativeScale3D({ X = want.scale[1] / sx, Y = want.scale[2] / sy, Z = want.scale[3] / sz }) end)
end

-- Adds the sheath to a pillar or arc (placed or preview) unless it has one. Returns true when it now has it. again: a sheath that is
-- there already is set up again for this kind (a preview actor the game may reuse for the other piece).
local function sheathe(actor, kind, again)
    local class = permanent(STATIC_MESH_COMPONENT)
    if not class then return false end
    local parent, have
    local list = call(function() return actor:K2_GetComponentsByClass(class) end) or {}
    for _, e in ipairs(list) do
        local c = call(function() return e:get() end) or e
        local n = valid(c) and meshNameOf(c)
        if n == SHEATH_NAME then have = c end
        if n == COLUMN_NAME then parent = c end
    end
    if have then
        if again and parent then placeSheath(have, parent, kind) end
        return true
    end
    if not parent then return false end
    local mesh = call(function() return LoadAsset(SHEATH_MESH) end)
    if not valid(mesh) then return false end
    local c = call(function() return actor:AddComponentByClass(class, true, IDENTITY, false) end)
    if not valid(c) then return false end
    call(function() c:K2_AttachToComponent(parent, NAME_None, 0, 0, 0, false) end)
    call(function() c:SetStaticMesh(mesh) end)
    placeSheath(c, parent, kind)
    call(function() c:SetCollisionEnabled(0) end)
    call(function() c:SetCastShadow(false) end)
    return true
end

-- The preview gets its sheath once (a few tries: its component may not be there in the first frame).
local function sheathePreview(preview, kind)
    local id = tostring(addressOf(preview)) .. ' ' .. kind
    local t = S.sheathTry
    if not t or t.id ~= id then t = { id = id, n = 0, done = false } S.sheathTry = t end
    if t.done or t.n >= SHEATH_TRIES then return end
    t.n = t.n + 1
    if sheathe(preview, kind, true) then t.done = true end
end

-- Looks at every placed pillar and arc a few seconds apart and gives the ones without a sheath one (after a load, or a build).
local function scanSheaths()
    for _, a in ipairs(FindAllOf(TABLE_CLASS) or {}) do
        local kind = valid(a) and kindOfRow(call(function() return a.m_BuildingType.Name:ToString() end))
        if kind and call(function() return a:GetFName():ToString():sub(1, 9) end) ~= 'Default__'
            and call(function() return a.bActorIsBeingDestroyed end) ~= true then
            if sheathe(a, kind) and not (S.sheathTold or {})[kind] then
                S.sheathTold = S.sheathTold or {}
                S.sheathTold[kind] = true
                say(aKind(kind) .. ' has its sheath')
            end
        end
    end
end

-- The preview is drawn with the game's ghost material and without Nanite, from the column's own level-of-detail steps, and from a tile
-- away that is a flat green blob (the placed pillar, drawn the normal way, is fine). Forcing the mesh to its most detailed step makes it
-- the column (the user, 2026-12-11: "that looks good"). Done ONCE per preview it failed on the first arc preview, which stayed a blob until the
-- player changed piece (the user, 2026-12-11): WiseCore puts the piece's model on the preview a little after it appears (a mesh swap may drop
-- the forced step), so the first force can come before it. Now every static mesh part of the preview is looked at four times a second and
-- forced again whenever it is not at the most detailed step (reading the property first: nothing is written to a part that is right).
local LOD_EVERY_S = 0.25
local function fullDetail(preview, now)
    if now - S.lodAt < LOD_EVERY_S then return end
    S.lodAt = now
    local class = permanent(STATIC_MESH_COMPONENT)
    local list = class and call(function() return preview:K2_GetComponentsByClass(class) end)
    local set, seen = 0, 0
    local function force(c)
        if not valid(c) then return end
        seen = seen + 1
        if call(function() return c.ForcedLodModel end) ~= 1 and call(function() c:SetForcedLodModel(1) return true end) then set = set + 1 end
    end
    if type(list) == 'table' then
        for _, c in ipairs(list) do force(call(function() return c:get() end) or c) end
    elseif list ~= nil then
        call(function() list:ForEach(function(_, e) force(call(function() return e:get() end) or e) end) end)
    end
    if set > 0 then say(string.format('the preview is drawn at full detail (%d of %d parts set)', set, seen)) end
end

-- One frame while a pillar preview is out. Returns false once there is none.
local function pass()
    local h = S.path and call(function() return StaticFindObject(S.path) end)
    if not valid(h) then letGo(nil, nil) return false end
    local brush, preview, kind = piecePreview(h)
    if not brush or kind ~= S.kind then letGo(h, nil) return false end
    local now = os.clock()
    fullDetail(preview, now)
    sheathePreview(preview, kind)
    local pawn = call(function() return h:GetOwner() end)
    local pc = valid(pawn) and call(function() return pawn.Controller end)
    local p = vec(call(function() return brush:K2_GetActorLocation() end))
    local brot = call(function() return brush:K2_GetActorRotation() end)
    local rot = call(function() return h.m_FreeRotation end)
    local f = call(function() return rot.Yaw end)
    if not (valid(pc) and p and brot and type(f) == 'number') then letGo(h, brush) return true end
    claim(brush)
    listPillars(preview, now)
    local ignore = { brush, preview }
    local view = look(pc, pawn, ignore, S.traced > 0)
    if not view then letGo(h, brush) return true end
    view.frame = view.aim and tileAt(view.aim, pawn, ignore)
    if view.aim and not view.frame then view.why = 'no building tile under the aim' end
    local cur = { x = p.x, y = p.y, z = p.z, yaw = call(function() return brot.Yaw end) or 0,
        pitch = call(function() return brot.Pitch end) or 0, roll = call(function() return brot.Roll end) or 0 }
    -- alt + wheel: the game turns its free rotation, and this mod writes the angle it wants over it every frame, so a rotation is seen as a
    -- difference from what this mod wrote last. Each click is one step round the directions of a triangle floor (the pillar's own turn: spots.lua).
    if S.kind == 'pillar' and S.wroteYaw then
        local d = spots.turn(f, S.wroteYaw)
        if math.abs(d) > 0.5 then
            S.turns = S.turns + (d > 0 and 1 or -1)
            say(string.format('turned by the player: %s (free rotation %.1f, written %.1f), direction %d of 3', d > 0 and 'one step on' or 'one step back', f, S.wroteYaw, S.turns % 3))
        end
    end
    local out = spots.decide(S.decide, {
        turns = S.turns, kind = S.kind, view = view, pillars = S.pillars, arcs = S.arcs, cur = cur, now = now,
        floor = function(at) return grid.floorAt(at, pawn, ignore, FLOOR_ABOVE, FLOOR_BELOW) end,
        blocked = function(at) return blockerAt(pawn, at, ignore, S.kind) end,
    })
    -- the log: each new spot (or refusal) once, and the first frames on a spot with how far the preview still is from it
    local why, detail = out.why, nil
    if not out.spot and why == 'no spot' then
        local category, numbers
        if S.kind == 'pillar' then category, numbers = spots.explain(view, S.pillars) end
        if S.kind == 'arc' then why = 'no pillar stack or arc under the aim, or every side of it is taken'
        else why, detail = category or view.why or 'no free spot on the tile under the aim', numbers or view.detail end
    end
    local key = out.spot and string.format('%s %.0f %.0f %.0f %.0f', out.spot.kind, out.spot.x, out.spot.y, out.spot.z, out.spot.yaw) or why
    if key ~= S.lastKey then
        S.lastKey, S.frames = key, 0
        if out.spot then
            S.traces[out.spot.kind] = (S.traces[out.spot.kind] or 0) + 1
            if S.traces[out.spot.kind] <= TRACE_SPOTS then S.traced = TRACE_FRAMES end
            say(string.format('spot: %s at %.1f, %.1f, %.1f, yaw %.1f%s', out.spot.kind, out.spot.x, out.spot.y, out.spot.z, out.spot.yaw,
                view.seam and ' (aimed at a seam)' or ''))
        elseif why ~= S.lastWhy or (detail and now - S.detailAt >= DETAIL_S) then
            S.detailAt = now
            say('no spot: ' .. why .. (detail and (' (' .. detail .. ')') or ''))
        end
        S.lastWhy = why
    end
    S.frames = S.frames + 1
    if out.gap and (S.frames == 3 or S.frames == 20 or S.frames == 60) then
        say(string.format('  frame %d: %.1f cm sideways, %.1f up, %.1f degrees round, pitch %.1f, roll %.1f from the spot; gate %s',
            S.frames, out.gap.xy, out.gap.z, out.gap.yaw, out.gap.pitch, out.gap.roll, out.open and 'open' or 'shut'))
    end
    S.spot = out.spot
    if not out.spot then
        S.lastKey = nil
        S.wroteYaw = f -- no spot to write an angle for: a turn the player makes now counts from here
        hover(h, brush, p, view.hit)
        return true
    end
    -- angle: the spot's, upright
    local want = out.spot.yaw
    if math.abs(spots.turn(f, want)) > 0.01 and not pcall(function() rot.Yaw = want end) then return letGo(h, brush) or true end
    S.wroteYaw = want
    local pr, rr = call(function() return rot.Pitch end), call(function() return rot.Roll end)
    if (type(pr) == 'number' and math.abs(pr) > 0.01) or (type(rr) == 'number' and math.abs(rr) > 0.01) then
        pcall(function() rot.Pitch, rot.Roll = 0, 0 end)
        if not S.rotTold then
            S.rotTold = true
            say(string.format('the free rotation had pitch %.1f, roll %.1f: written to 0, now %s, %s', pr or 0, rr or 0,
                tostring(call(function() return rot.Pitch end)), tostring(call(function() return rot.Roll end))))
        end
    end
    -- position: the handler's offset that puts the preview on the spot two frames from now (spots.steer)
    local t = call(function() return h.m_FreeTranslate end)
    local at = vec(t)
    if not at then return letGo(h, brush) or true end
    adopt(brush, at)
    local to, g, regime = spots.steer(S.model, p, at, out.spot, view.hit)
    if not (to and put(t, to)) then
        -- nothing to steer from, or an offset that is not sane: the gate shuts and the preview is held over the game's own spot
        setGate(false)
        put(t, { x = S.base.x, y = S.base.y, z = S.base.z + HOVER_CM })
        return true
    end
    -- the regime the preview was found in, logged when it changes (at most once a second): what the next log needs to tell a glide
    -- from a snap. A frame the camera's hit point had to stand in for gets the trace again.
    if regime ~= S.regime and now - S.regimeAt >= 1 then
        S.regimeAt = now
        say(string.format('regime %s -> %s at preview %.1f, %.1f, %.1f, spot %.1f, %.1f, %.1f, game spot %.1f, %.1f, %.1f', tostring(S.regime), regime,
            p.x, p.y, p.z, out.spot.x, out.spot.y, out.spot.z, g.x, g.y, g.z))
        if regime:find('?', 1, true) and S.traced < 12 then S.traced = 12 end
    end
    S.regime = regime
    if S.traced > 0 then
        S.traced = S.traced - 1
        log(string.format('trace p %.1f %.1f %.1f  T %.1f %.1f %.1f  G %.1f %.1f %.1f  spot %.1f %.1f %.1f  %s  hit %s %s%s', p.x, p.y, p.z, at.x, at.y, at.z,
            g.x, g.y, g.z, out.spot.x, out.spot.y, out.spot.z, regime,
            view.hit and string.format('%.1f %.1f %.1f', view.hit.x, view.hit.y, view.hit.z) or '-', view.hitName or '', out.open and ' open' or ''))
    end
    -- the gate: open only on a spot, arrived
    if out.open ~= (S.gate == 1) then
        say(string.format('gate %s (%s) at preview %.1f, %.1f, %.1f', out.open and 'open' or 'shut', out.why, p.x, p.y, p.z))
    end
    setGate(out.open)
    return true
end

-- ---- the console's storage ---------------------------------------------------------------------------------------
-- The Portal Console's row in the game's container-item table (DT_ItemTableContainerItems) is WiseCore's copy of the Sand Silo's: it takes
-- SpiceSand, SpiceResidue, FlourSand and MelangeSpice. The console takes only Spice Residue, so the other items are removed from the row's
-- AllowedItems here (a set: the callback of ForEach gets the element first). Looked at again once a minute, since WiseCore puts the row back as
-- it was if the game reloads the table. Nothing is touched while the set already holds exactly the kept item.
local FILTER = { path = '/Game/Dune/Systems/Items/DT_ItemTableContainerItems.DT_ItemTableContainerItems', row = 'WC_PortalConsole', keep = 'SpiceResidue' }
local filterState, filterTick = nil, 0 -- the loop runs every SHEATH_SCAN_S seconds

local function allowedNames(set)
    local names = {}
    local ok = pcall(function() set:ForEach(function(a, b) names[#names + 1] = ((b or a):get()).Name:ToString() end) end)
    return ok and names or nil
end

local function trimFilter()
    -- while the row is not there (WiseCore adds it at start) or is not right: every tick for a minute, then once a minute; once it holds, once a minute
    filterTick = filterTick + 1
    local every = (filterState ~= 'ok' and filterTick <= 20) and 1 or 20
    if filterTick % every ~= 0 then return end
    local dt = call(function() return StaticFindObject(FILTER.path) end)
    if not valid(dt) then return end
    local row = call(function() return dt:FindRow(FILTER.row) end)
    local stats = row and call(function() return row.ContainerItemStats end)
    local set = stats and call(function() return stats.AllowedItems end)
    if not set then return end
    local names = allowedNames(set)
    if not names then if filterState ~= 'unreadable' then log('the console storage filter could not be read') end filterState = 'unreadable' return end
    local extra, has = {}, false
    for _, n in ipairs(names) do if n == FILTER.keep then has = true else extra[#extra + 1] = n end end
    if #extra == 0 and has then
        if filterState ~= 'ok' then log('the console takes only ' .. FILTER.keep .. ' (its filter row was already cut down)') end
        filterState = 'ok'
        return
    end
    for _, n in ipairs(extra) do pcall(function() set:Remove({ Name = FName(n) }) end) end
    if not has then pcall(function() set:Add({ Name = FName(FILTER.keep) }) end) end
    local after = allowedNames(set) or {}
    local good = #after == 1 and after[1] == FILTER.keep
    log(string.format('the console storage filter: %s -> %s%s', table.concat(names, ', '), table.concat(after, ', '),
        good and ' (cut down to ' .. FILTER.keep .. ')' or ' (NOT what was wanted: Remove/Add did not work as expected)'))
    filterState = good and 'ok' or 'failed'
end

local errors, lastError = 0, nil
local function report(err)
    errors = errors + 1
    if err ~= lastError or errors % 600 == 1 then log('error (' .. errors .. '): ' .. tostring(err)) end
    lastError = err
end

-- Looks for a pillar preview 4 times a second; while one is out, a pass every frame.
local function start()
    LoopInGameThreadWithDelay(LOOK_MS, function()
        if S.running then return end
        local ok, h = pcall(lookForHandler)
        if not (ok and h) then return end
        local ok2, brush, _, kind = pcall(piecePreview, h)
        if not (ok2 and brush and kind) then return end
        S.path = call(function() return h:GetFullName():match('^%S+ (.+)$') end)
        if not S.path then return end
        S.kind, S.gate, S.wroteYaw = kind, 0, nil
        S.running, S.lastKey, S.frames, S.dirty, S.told = true, nil, 0, true, 0 -- the log's line count starts again for each preview
        S.decide = spots.newState()
        say(aKind(kind) .. ' preview is out')
        local handle
        handle = LoopInGameThreadWithDelay(1, function()
            if not S.running then return end
            local ok3, more = pcall(pass)
            if not ok3 then report(more) end
            if not (ok3 and more) then
                if not ok3 then pcall(letGo, nil, nil) end
                S.running, S.path = false, nil
                pcall(setGate, false)
                pcall(claim, nil)
                say('the ' .. tostring(S.kind) .. ' preview is gone')
                pcall(CancelDelayedAction, handle)
            end
        end)
    end)
end

-- A placeable was built: the log says where it went and whether the gate was open (the click-time check follows the same list).
local function onPlaced(_, param)
    S.dirty = true
    local placed = call(function() return param:get() end)
    if not valid(placed) then return end
    local kind = kindOfRow(call(function() return placed.m_BuildingType.Name:ToString() end))
    if not kind then return end
    local l = vec(call(function() return placed:K2_GetActorLocation() end))
    local r = call(function() return placed:K2_GetActorRotation() end)
    if not l or not r then return end
    local off = S.spot and string.format('%.1f cm sideways and %.1f up from its spot', math.sqrt((l.x - S.spot.x) ^ 2 + (l.y - S.spot.y) ^ 2),
        l.z - S.spot.z) or 'no spot'
    log(string.format('built ' .. aKind(kind) .. ' at %.1f, %.1f, %.1f, yaw %.1f, pitch %.1f, roll %.1f; the gate was %s; %s', l.x, l.y, l.z,
        call(function() return r.Yaw end) or 0, call(function() return r.Pitch end) or 0, call(function() return r.Roll end) or 0,
        S.gate == 1 and 'open' or 'shut', off))
    -- shut again at once: the next pass opens it once the preview has settled on its next spot (an open gate has no overlap check)
    setGate(false)
end

-- ---- settings (Scripts/settings.lua; mod.ini, edited in the launcher's gear or in Mod Settings) ----------------------------------------
-- A launcher's update keeps the user's mod.ini, so a new version's settings would show in no menu. The package ships its own as mod.ini.default;
-- mod.ini is rebuilt from it with the user's values, before anything reads it.
do
    local added, why = dofile(NativeSharedFolder() .. '/settings_upgrade.lua').apply(ROOT .. '/mod.ini', ROOT .. '/mod.ini.default')
    if added and #added > 0 then
        log('settings added to mod.ini by this version: ' .. table.concat(added, ', '))
    elseif not added and not why:find('^no ') then
        log('mod.ini could not be updated with this version\'s settings: ' .. why)
    end
end
local settings = dofile(ROOT .. '/Scripts/settings.lua').new(ROOT .. '/mod.ini')
local function settingsText()
    local s = settings.all(true)
    return string.format('mod.ini holds a console power draw of %d (the game uses the value WiseCore read when it started; a change applies at the next start) and a fuel price of %g times the standard', s.consolePower, s.fuelMultiplier)
end
log('settings: ' .. settingsText())
-- Mod Settings (NckDotCom's menu), when installed: it writes mod.ini, then asks to apply. The fuel multiplier is read from the file again every few seconds anyway.
local linked, linkWhy = pcall(function()
    dofile(NativeSharedFolder() .. '/mod_settings_link.lua').start({ id = 'Portals', root = ROOT, log = log,
        onApply = function() log('settings read: ' .. settingsText()) return true end })
end)
if not linked then log('Mod Settings link: ' .. tostring(linkWhy)) end

-- ---- start ------------------------------------------------------------------------------------------------------
for _, piece in pairs(PIECES) do pcall(function() ModRef:SetSharedVariable(piece.gate, 0) end) end -- shut at start, whatever an earlier run left
local hooked = pcall(RegisterHook, PLACED, onPlaced)
start()
LoopInGameThreadWithDelay(SHEATH_SCAN_S * 1000, function() pcall(scanSheaths) pcall(trimFilter) end)
local okConsoles, errConsoles = pcall(consoles.start, { log = log })
if not okConsoles then log('the console prompts could not start: ' .. tostring(errConsoles)) end
log(string.format('ready (%s): the pillar and arc pieces follow their spots; placement hook %s', manifest().version, hooked and 'on' or 'OFF'))
