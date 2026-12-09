-- Elevator pieces' build preview, shown where the console will stand. While the player places (or moves) a call
-- console or a platform on a building grid, the game's own preview is steered onto the console's spot and angle (the
-- rules the scan places consoles by: floors.consoleSpot), so the game builds, and saves, the piece right there.
--
-- How (measured in game for Placement Snap, 2026-11-28; MODDING-NOTES "The build preview"):
-- - The player's build handler (pawn.m_DuneBuildSystemComponent.m_BrushHandler) keeps the preview's angle
--   (m_FreeRotation) and a world offset to the game's own spot (m_FreeTranslate). The preview glides 44 % of the way
--   to a change per frame, so the offset is steered by where the preview stands, a share of the gap per frame.
-- - The game's own spot is where the crosshair is, so the spot is worked out from that point, and only when it is
--   on a floor (the game judges the surface under the crosshair) of a building (a line trace down; the grid: the
--   scan's, opts.grid). Elsewhere the preview is the game's; the scan still snaps the console.
-- - One Alt+wheel notch turns one console direction: BuildingSettings' m_FreeRotateSpeed is 45 meanwhile, 30 on a
--   triangle floor (the game's value, read at start, is put back after).
-- - Placement Snap (also in this repository) stands down for a preview while the shared variable PreviewSteeredBy
--   holds its brush's address. It is held the whole time an Elevator piece's preview is out, steered or not: 0.10.0
--   let go whenever the crosshair left a floor for a frame, Placement Snap snapped the console then (at a neighbour's
--   height), and its height offset stayed in once this mod took the preview back: the preview sank (2026-12-02).
-- Cost: with no Elevator preview out, a player lookup 4 times a second (0.3 ms); with one, per frame a few field reads
-- and writes and two short line traces (0.02 ms each).
-- RULE: check valid(o) before using any object from a property or a lookup (game.lua says why).
local P = {}

local PLACEABLE_BRUSH = '/Script/DuneSandbox.PlaceableBrush'
local BUILDING_SETTINGS = '/Script/DuneSandbox.Default__BuildingSettings'
local KISMET = '/Script/Engine.Default__KismetSystemLibrary'
P.CLAIM = 'PreviewSteeredBy'
local STEP = 45              -- degrees: the Alt+wheel step while the preview is steered
local LOOK_MS = 250          -- an Elevator preview is looked for this often
local SIGHT_CM = 3000        -- the camera's line of sight is followed this far
local FLOOR_NZ = 0.7         -- a surface whose normal points at least this much up is a floor
local GAIN = 0.35            -- share of the gap the offset closes per frame (the game glides the preview too)
local VISIBILITY = 0         -- TraceTypeQuery1
local NO_COLOUR = { R = 0, G = 0, B = 0, A = 0 }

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
local function diff(a, b) return (a - b + 180) % 360 - 180 end

-- Class objects and class defaults: the engine never frees them, so they are found once and kept.
local fixed = {}
local function permanent(path)
    if fixed[path] then return fixed[path] end
    local o = call(function() return StaticFindObject(path) end)
    if valid(o) then fixed[path] = o return o end
end

-- opts.kinds: preview row (building type) -> kind (passed on to target); opts.target(kind, aim, frame, yaw): the console's
-- { x, y, yaw, step } for a piece at aim (a point { x, y, z }) turned to yaw, on frame ({ x, y, yaw } of a building, plus
-- tri = { x, y, yaw } when a triangle floor is under aim), or nil; step: the degrees one Alt+wheel notch turns the
-- preview there (45 by default: on a square grid; 30 on a triangle floor);
-- opts.grid(p, pawn, ignore): the building grid at p ({ x, y, yaw }: through the middle of its tiles) or nil, looking
-- down through `ignore`; opts.log(text).
function P.install(opts)
    local S = {
        path = nil, running = false,
        rot = { intent = 0, written = nil },
        ours = { x = 0, y = 0 }, wrote = nil, brush = nil,
        own = nil, stepped = false, claimed = 0, told = nil,
    }
    local bs = permanent(BUILDING_SETTINGS)
    S.own = bs and call(function() return bs.m_FreeRotateSpeed end)

    local function lookForHandler()
        local pc = call(function() return FindFirstOf('DunePlayerController') end)
        local pawn = valid(pc) and call(function() return pc.Pawn end)
        local comp = valid(pawn) and call(function() return pawn.m_DuneBuildSystemComponent end)
        local h = valid(comp) and call(function() return comp.m_BrushHandler end)
        if valid(h) then return h end
    end

    -- The Elevator piece being previewed: its brush, its preview actor and its kind; nil for anything else.
    local function elevatorPreview(h)
        local brush = call(function() return h.m_BuildableBrush end)
        if not valid(brush) then return nil end
        local placeable = permanent(PLACEABLE_BRUSH)
        if not placeable or call(function() return brush:IsA(placeable) end) ~= true then return nil end
        local preview = call(function() return brush.m_PlaceableBlueprint end)
        if not valid(preview) then return nil end
        -- WiseCore pieces share their base's class: the row tells which piece this is
        local row = call(function() return preview.m_BuildingType.Name:ToString() end)
        local kind = row and opts.kinds[row]
        if kind ~= nil then return brush, preview, kind end
    end

    -- Tells Placement Snap which preview this mod steers (0: none).
    local function claim(brush)
        local at = brush and addressOf(brush) or 0
        if at ~= S.claimed and pcall(function() ModRef:SetSharedVariable(P.CLAIM, at) end) then S.claimed = at end
    end

    local function trace(pawn, from, to, ignore)
        local kismet, hit = permanent(KISMET), {}
        if not kismet then return nil end
        local struck = call(function()
            return kismet:LineTraceSingle(pawn, V(from), V(to), VISIBILITY, false, ignore, 0, hit, true, NO_COLOUR, NO_COLOUR, 0)
        end)
        if struck == true then return hit end
    end

    -- The point the crosshair is on, when it is a floor: { x, y, z }.
    local function aimOnFloor(pc, pawn, ignore)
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
        local normal = hit and vec(call(function() return hit.ImpactNormal end))
        if at and normal and normal.z >= FLOOR_NZ then return at end
    end

    -- The building grid at the tile under p ({ x, y, yaw }), or nil: the same as the scan's (opts.grid, game.grid).
    -- Items in between (a rug, a table) are looked through.
    local function gridUnder(pawn, p, ignore) return opts.grid(p, pawn, ignore) end

    -- The game's Alt+wheel step: 45 degrees while steering (set again whenever something else changed it), the
    -- game's own (read at start) after.
    local function alignStep(on, step)
        if not (bs and type(S.own) == 'number') then return end
        if on then
            step = step or STEP
            if call(function() return bs.m_FreeRotateSpeed end) ~= step then pcall(function() bs.m_FreeRotateSpeed = step end) end
            S.stepped = true
        elseif S.stepped then
            pcall(function() bs.m_FreeRotateSpeed = S.own end)
            S.stepped = false
        end
    end

    -- Takes this mod's share out of the game's position offset, unless the game has reset it (a new preview).
    local function release(h)
        if S.wrote and h then
            local t = call(function() return h.m_FreeTranslate end)
            local cur = vec(t)
            if cur and math.abs(cur.x - S.wrote.x) < 0.01 and math.abs(cur.y - S.wrote.y) < 0.01 then
                local x, y = cur.x - S.ours.x, cur.y - S.ours.y
                pcall(function() t.X, t.Y = x, y end)
            end
        end
        S.ours, S.wrote, S.brush = { x = 0, y = 0 }, nil, nil
    end

    local function letGo(h)
        release(h)
        alignStep(false)
        claim(nil)
        S.rot.written = nil
    end

    -- No spot this frame (the crosshair off a building's floor): the preview is the game's again, but still claimed.
    local function idle(h, brush)
        release(h)
        alignStep(false)
        claim(brush)
        S.rot.written = nil
    end

    -- One frame while an Elevator piece's preview is out. Returns false once there is none.
    local function pass()
        local h = S.path and call(function() return StaticFindObject(S.path) end)
        if not valid(h) then return false end
        local brush, preview, kind = elevatorPreview(h)
        if not brush then
            letGo(h)
            return false
        end
        local pawn = call(function() return h:GetOwner() end)
        local pc = valid(pawn) and call(function() return pawn.Controller end)
        local p = vec(call(function() return brush:K2_GetActorLocation() end))
        local rot = call(function() return h.m_FreeRotation end)
        local f = call(function() return rot.Yaw end)
        if not (valid(pc) and p and type(f) == 'number') then
            idle(h, brush)
            return true
        end
        local ignore = { brush, preview }
        local aim = aimOnFloor(pc, pawn, ignore)
        local frame = aim and gridUnder(pawn, aim, ignore)
        -- the angle the player turns the preview to: every change the game made since this mod's last write
        if S.rot.written == nil then S.rot.intent = f % 360 else S.rot.intent = (S.rot.intent + diff(f, S.rot.written)) % 360 end
        local spot = frame and opts.target(kind, aim, frame, S.rot.intent)
        if not spot then
            idle(h, brush)
            return true
        end
        if not S.told then S.told = true opts.log('preview: shown where the console will stand') end
        claim(brush)
        if math.abs(diff(f, spot.yaw)) > 0.01 and not pcall(function() rot.Yaw = spot.yaw end) then
            S.rot.written = nil
        else
            S.rot.written = spot.yaw
        end
        alignStep(true, spot.step)
        local t = call(function() return h.m_FreeTranslate end)
        local cur = vec(t)
        if not cur then return true end
        local id = addressOf(brush)
        if S.brush ~= id then S.ours, S.brush = { x = 0, y = 0 }, id end -- a new preview starts from the game's offset
        local dx, dy = (spot.x - p.x) * GAIN, (spot.y - p.y) * GAIN
        local x, y = cur.x + dx, cur.y + dy
        if pcall(function() t.X, t.Y = x, y end) then
            S.ours = { x = S.ours.x + dx, y = S.ours.y + dy }
            S.wrote = { x = x, y = y }
        end
        return true
    end

    local errors, lastError = 0, nil
    local function report(err)
        errors = errors + 1
        if err ~= lastError or errors % 600 == 1 then opts.log('preview error (' .. errors .. '): ' .. tostring(err)) end
        lastError = err
    end

    -- Looks for an Elevator preview 4 times a second; while one is out, a pass every frame.
    LoopInGameThreadWithDelay(LOOK_MS, function()
        if S.running then return end
        local ok, h = pcall(lookForHandler)
        if not (ok and h) then return end
        local ok2, found = pcall(elevatorPreview, h)
        if not (ok2 and found) then return end
        S.path = call(function() return h:GetFullName():match('^%S+ (.+)$') end)
        if not S.path then return end
        S.running, S.told = true, nil
        local handle
        handle = LoopInGameThreadWithDelay(1, function()
            if not S.running then return end
            local ok3, more = pcall(pass)
            if not ok3 then report(more) end
            if not (ok3 and more) then
                if not ok3 then pcall(letGo, nil) end
                S.running, S.path = false, nil
                pcall(CancelDelayedAction, handle)
            end
        end)
    end)
end

return P
