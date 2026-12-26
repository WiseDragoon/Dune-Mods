-- DragBuild 0.3 (single player): one-click building, dragged areas of foundations, floors and walls, and flying inside
-- your claims. Settings: mod.ini (the launcher's gear, or Mod Settings in the game's Settings), applied at once.
--   * One click builds a piece (FastBuild's timers, NckDotCom, public domain): no more holding the button.
--   * Hold the button on a foundation, floor or rooftop (square or triangle) for 250 ms and drag: the click builds the
--     first one, the area between it and where you look follows your aim (a preview you can walk on), and letting go
--     builds the rest. Triangles are laid in rows and turned into hexagons (P.triGrid).
--     Walls, doors, passages and gates drag on the wall's own vertical plane, along it and up; railings and angled
--     roofs along a line; stairs and ramps sideways and along their slope, each row a step lower or higher; pillars
--     straight up or down.
--     Cells already built or outside your claim are left out; the area stops where your materials run out.
--   * F7 flies (up and down on the flying vehicles' Ascend and Descend keys), inside your own land claims only.
-- How each part was found and proven in game: DragBuild/research/feasibility.md. Pure logic: plan.lua
-- (tests/plan_test.lua); settings: settings.lua; the game: game.lua; previews: preview.lua; flying: fly.lua.
local DIR = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/[^/]+$')
local ROOT = DIR:match('^(.*)/[^/]+$') or (DIR .. '/..')
local P = dofile(DIR .. '/plan.lua')
local Settings = dofile(DIR .. '/settings.lua')
local G = dofile(DIR .. '/game.lua')
G.keyText = Settings.keyText
local Preview = dofile(DIR .. '/preview.lua')(G)
local Fly = dofile(DIR .. '/fly.lua')(G)
local call, valid = G.call, G.valid

-- Development reloads (DevBridge runs this file again in its own Lua state): stop the earlier instance first.
if _G.DragBuildApp and _G.DragBuildApp.stop then pcall(_G.DragBuildApp.stop) end
local app = { on = true, version = '1.1.0' }
_G.DragBuildApp = app

-- No fixed size: the player's land claim and materials are the limits (the user, 2026-12-03: "the fief plots are our
-- limit"; 0.1 stopped at 10 a side). SPAN only guards against the absurd: 60 pieces a side is about 300 m.
local SPAN = 60
local CLAIM_CHECKS = 150 -- new cells checked against the claim per frame (5 queries each, about 0.01 ms a query): a
                         -- huge area fills in over a few frames instead of a stutter
local PER_FRAME = 4     -- pieces sent per frame: the game kicks a player past 10 actions in one frame
local REACH_CM = 6000   -- the aim is followed this far
local cfg = Settings.parse(Settings.read(ROOT .. '/mod.ini'))
app.fileSeen = Settings.describe(cfg) -- what mod.ini said when last read (the watcher in frame)
-- A drag needs the button held cfg.holdMs (250 ms unless set); a shorter click builds just its piece (the user,
-- 2026-12-02: the game's snapping moves the aim a cell during a quick click).
Fly.configure(cfg)
local START_S = 0.6     -- the click's own piece must appear this soon after the press, else there is no drag
local ORIGIN = 2        -- EPieceSelectionOrigin::Extended: what the game sends for a foundation beside others
-- How each build group drags (feasibility.md §3, §15): 'floor' on the horizontal plane; 'wall' on the wall's vertical
-- plane, along it and up from the clicked piece; 'line' along it only; 'slope' sideways and up and down the slope.
local DRAG = { Foundation = 'floor', Floor = 'floor', Rooftop = 'floor',
    Foundation_Wedge = 'floor', Floor_Wedge = 'floor', -- triangles; the game counts triangle rooftops as Floor_Wedge
    Wall = 'wall', Wall_Half = 'wall', Door_Frame = 'wall', Door_Frame_Tall = 'wall', Door_Frame_Wide = 'wall',
    PrudenceDoor_Frame = 'wall', Passageway = 'wall', Passageway_Wide = 'wall', Gate_Big = 'wall', Railing = 'line',
    -- Angled roofs only sideways (the user, 2026-12-03): built ones stand 512 cm apart along their own yaw, level
    -- (live, 91 of them), the line's own axis.
    Roof_Half = 'line',
    -- Stairs and ramps sideways, and forward and back "following the inclination" (the user, 2026-12-26). The user's own
    -- stand 512 cm apart sideways, and the next one down is a tile further and its own height lower. The "wide" ones are
    -- three tiles deep, but one wide.
    Stairs = 'slope', Stairs_Half = 'slope', Ramp = 'slope', Ramp_Half = 'slope', Ramp_Wide = 'slope',
    -- 'column': straight up or down from the clicked one (the user, 2026-12-03: pillars, and rounded walls "should
    -- stack vertically"; a rounded wall is a corner piece, one storey: 384 cm, the half one 192)
    Pillar = 'column', Pillar_Corner = 'column', Wall_Round_Corner = 'column', Wall_Round_Corner_Half = 'column' }
-- Groups that also drag on a vertical plane, up (and down) from the clicked piece: when the line of sight doesn't meet
-- their level or the ground (looking at the air), as in Windrose (the user, 2026-12-02).
local STACKS = { Foundation = true, Foundation_Wedge = true }
-- Triangle groups: laid in rows, turned into hexagons (P.triGrid), the user's own pattern (2026-12-26).
local TRIANGLES = { Foundation_Wedge = true, Floor_Wedge = true }
local REFUSALS = { [100] = 'refused', [101] = 'not stable', [103] = 'in the way of something', [104] = 'outside your claim',
    [106] = 'inside something', [110] = 'you were in the way', [116] = 'not enough materials',
    [130] = 'too far from you', error = 'could not be sent' }

local drag    -- the drag in progress: { pending, pressedAt, pressTick, row, info, kind, start, yaw, building, armed,
              --   grid, jMin, jMax, mesh, top, occupied, claim, i, j, build, skipped }
local queue   -- cells being built after a release: { d, items, next, placed, failed, waiting }
local lmbWas, pawnAddr = false, nil

-- Development only: DevBridge can run this copy beside an installed older DragBuild by naming the drag kinds it
-- handles (`_G.DragBuildDevKinds = { wall = true, line = true }` before its dofile): it then leaves one click, flying and
-- the other kinds to the installed copy, so the two never both act.
local DEV_KINDS = rawget(_G, 'DragBuildDevKinds')

local function key(c) return c.i .. ',' .. c.j end

-- The game's own preview is hidden while an area is dragged (the user saw it beside the area's previews); shown again
-- after. The game may show it again by itself, so it is hidden every frame of the drag.
local hiddenBrush
local function hideBrush(st, hide)
    if hide and st.brush then
        call(function() st.brush:SetActorHiddenInGame(true) end)
        hiddenBrush = G.pathOf(st.brush)
    elseif not hide and hiddenBrush then
        local b = G.find(hiddenBrush)
        if b then call(function() b:SetActorHiddenInGame(false) end) end
        hiddenBrush = nil
    end
end

local function cancel(why)
    if why then G.log('drag cancelled: ' .. why) end
    drag = nil
    Preview.hideAll()
    hideBrush(nil, false)
end


-- ---- pressing: is it a foundation, and does the click build one? ------------------------------------------------
local function onPress(st)
    if queue or G.mode(st) ~= 0 or not st.brush then return end
    local row = G.brushRow(st)
    local info = row and G.row(row)
    local kind = cfg.dragging and info and DRAG[info.group]
    if kind and (not DEV_KINDS or DEV_KINDS[kind]) then
        drag = { pending = true, pressedAt = os.clock(), pressTick = G.tick, row = row, info = info, kind = kind }
    end
end

-- The drag starts from the piece the click built: its exact place, turn and building, as the game reports them.
-- Only a piece added since the frame before the press was seen counts (the game may build it before this frame's
-- poll notices the button): G.lastNative still holds the previous click's piece otherwise.
local function begin(st)
    local n = G.lastNative
    if not (n and n.tick >= drag.pressTick - 1) then
        if os.clock() - drag.pressedAt > START_S then drag = nil end -- the click built nothing (a red preview)
        return
    end
    local d = drag
    d.pending = false
    d.yaw, d.building, d.start = n.yaw, n.building, n
end

-- Held long enough: a drag. The grid is laid on the clicked piece, in steps of its own size; the heavier work (listing
-- the pieces nearby, about 6 ms) waits for this, so a plain click costs nothing.
local function arm(st)
    local d = drag
    local n = d.start
    d.armed = true
    d.mesh = G.brushMesh(st)
    local minX, maxX, maxZ, minY, maxY = G.meshBounds(d.mesh)
    local width, height = P.steps(minX or -256, maxX or 256, maxZ or 384)
    local start = { x = n.x, y = n.y, z = n.z }
    if d.kind == 'floor' then
        d.triangles = TRIANGLES[d.info.group] or false
        d.grid = d.triangles and P.triGrid(start, n.yaw, P.triAlong(n.yaw, G.buildingYaw(n.building) or n.yaw))
            or P.grid(start, n.yaw)
        d.top = maxZ or 384
        d.canStack = cfg.vertical and STACKS[d.info.group] or false
        d.stackStep = height
    elseif d.kind == 'column' then
        -- One storey per piece (every Atreides pillar piece is 384 cm: live 2026-12-03, and stacks stand 384 apart).
        -- Its own width, not a whole tile: the claim check looks at the pillar, not a wall's width around it.
        d.grid, d.top = P.wallGrid(start, n.yaw, math.max(100, (maxX or 62) - (minX or -62)), height), height
    elseif d.kind == 'slope' then
        d.grid, d.top = P.slopeGrid(start, n.yaw, width, (P.steps(minY or -256, maxY or 256, height)), height), height
    else
        d.grid, d.top = P.wallGrid(start, n.yaw, width, height), height
        if d.kind == 'line' then
            d.jMin, d.jMax = 0, 0 -- railings, angled roofs: a line
        end
    end
    d.occupied = G.occupied(d.grid, SPAN, P, d.kind == 'slope')
    if d.kind == 'wall' then
        -- Up and along; down too (built top-down) unless a floor or foundation holds the clicked one up, so a low aim
        -- never digs walls into the floor (the user, 2026-12-03, "if I start a wall on a top corner I can not drag it
        -- down"). Down when a wall stands under it (the wall face goes on below) or nothing within 40 cm does. The
        -- trace starts 40 cm under its pivot, below every wall model's bottom (-10 to -32 cm): 0.3.3 started it inside
        -- the clicked wall, whose own collision answered, so every wall counted as resting.
        local onWall = d.occupied['0,-1'] == true
        d.restsOn = not onWall and G.groundBelow(st, { x = n.x, y = n.y, z = n.z - 40 }, 40) ~= nil
        d.jMin, d.jMax = d.restsOn and 0 or nil, nil
    end
    d.claim, d.i, d.j, d.build, d.skipped = {}, nil, nil, {}, {}
    d.flat = { grid = d.grid, occupied = d.occupied, claim = d.claim } -- the horizontal plane, kept for switching back
    d.stacks = {}
    Preview.prepare(st)
    G.refreshResources(st)
    local built = 0
    for _ in pairs(d.occupied) do built = built + 1 end
    local kindText = d.triangles and string.format('triangles, rows along yaw %.0f', d.grid.yaw % 180) or d.kind
    if d.kind == 'wall' then
        kindText = d.restsOn and 'wall, up only: on a floor' or ('wall, up or down: ' .. (d.occupied['0,-1'] and 'a wall under it' or 'hanging'))
    end
    G.log(string.format('drag (%s) from %s at (%.0f, %.0f, %.0f) yaw %.1f in %s: model %s, steps %.0f x %.0f (top %.0f cm), '
        .. '%d cell(s) built nearby, cost %s', kindText, d.row, n.x, n.y, n.z, n.yaw, tostring(n.building and n.building:match('[^.]+$')),
        valid(d.mesh) and (call(function() return d.mesh:GetFName():ToString() end) or '?') or 'NONE', d.grid.si, d.grid.sj, d.top, built,
        (function() local t = {} for k, v in pairs(P.cost(d.info.cost, G.costMultiplier())) do t[#t + 1] = v .. ' ' .. k end return #t > 0 and table.concat(t, ', ') or 'nothing (free)' end)()))
end

-- ---- dragging: the area between the start and the aim ---------------------------------------------------------
-- The vertical plane through the clicked piece facing the player (along the grid axis most across the line of sight),
-- made the first time it is needed (its occupancy scan takes about 6 ms).
local function stackPlane(d, flat, dir)
    local along -- which of the two axes (triangles: of the three rows) the plane runs along
    if d.triangles then
        along = P.triAcross(d.yaw, dir)
    else
        local acrossA = math.abs(dir.x * flat.ax + dir.y * flat.ay) -- looking along the grid's first axis
        local acrossB = math.abs(dir.x * flat.bx + dir.y * flat.by)
        along = acrossA >= acrossB and 'b' or 'a'                  -- so the plane runs along the other one
    end
    local plane = d.stacks[along]
    if not plane then
        local start = { x = flat.x, y = flat.y, z = flat.z }
        local g
        if d.triangles then
            g = P.triGrid(start, d.yaw, along, d.stackStep)
        else
            g = P.wallGrid(start, d.yaw + (along == 'b' and 90 or 0), P.TILE, d.stackStep)
            g.pieceYaw = d.yaw -- the pieces keep the clicked one's turn, whichever way the plane runs
        end
        plane = { grid = g, occupied = G.occupied(g, SPAN, P), claim = {}, name = string.format('along %s, yaw %.0f', along, g.yaw) }
        d.stacks[along] = plane
    end
    return plane
end

local function replan(st)
    local d = drag
    local cells = P.rect(d.grid, d.i, d.j, SPAN, d.jMin, d.jMax)
    local budget, pending = CLAIM_CHECKS, false
    d.build, d.skipped = P.plan(cells, function(c)
        if c.i == 0 and c.j == 0 then return 'start' end
        local k = key(c)
        if d.occupied[k] then return 'occupied' end
        if d.claim[k] == nil then
            if budget <= 0 then
                pending = true
                return 'pending' -- checked on a later frame; not shown or built until then
            end
            budget = budget - 1
            d.claim[k] = G.allInClaim(st, P.footprint(d.grid, P.cellAt(d.grid, c.i, c.j)))
        end
        if not d.claim[k] then return 'claim' end
    end, P.affordable(P.cost(d.info.cost, G.costMultiplier()), G.available))
    local points = {}
    for _, c in ipairs(d.build) do points[#points + 1] = P.cellAt(d.grid, c.i, c.j) end
    -- Not all checked or shown yet (a big area appears over a few frames): plan again next frame.
    local shown = Preview.show(st, points, d.mesh)
    d.plannedAt = (shown and not pending) and os.clock() or 0
end

local function follow(st)
    local d = drag
    local from, dir = G.sight(st)
    if not from then return end
    -- The aimed cell. Floors: where the line of sight crosses the top of the pieces, so the crosshair rests on the
    -- preview; from below that level (a foundation started in a hollow, live 2026-12-02) it never crosses it, then the
    -- cell under whatever is looked at. Walls: where it crosses the wall's plane; looking along the wall, what is
    -- looked at. Stairs and ramps: where it crosses the slope's surface, else the same.
    local hit
    if d.kind == 'column' then
        -- The height on the pillar's own vertical line that the aim passes closest to: the same from every side.
        hit = P.rayToColumn(from, dir, d.grid, REACH_CM)
    elseif d.kind == 'floor' then
        local flat = d.flat.grid
        local level = flat.z + d.top
        local plane
        if not d.canStack then
            plane, hit = d.flat, P.rayToPlane(from, dir, level, REACH_CM) or G.lineOfSight(st, from, dir, REACH_CM)
        else
            -- Windrose's rule (the user): aiming at ground on the pieces' level, the drag is horizontal; at the air it
            -- turns vertical, on the plane through the clicked piece facing the player: up, or down when the aim
            -- passes under the piece's row before reaching the ground. "Ground on the level": ground or a piece at
            -- most the piece's height + 2.5 m under the aimed point.
            local los = G.lineOfSight(st, from, dir, REACH_CM)
            local function dist2(p)
                return p and ((p.x - from.x) ^ 2 + (p.y - from.y) ^ 2 + (p.z - from.z) ^ 2) or math.huge
            end
            local cross = from.z > level and dir.z < 0 and P.rayToPlane(from, dir, level, REACH_CM) or nil
            -- The column: where the aim meets the plane through the clicked piece, if it gets there before anything
            -- solid, and above the piece's top or below its bottom (within its own row, ground decides).
            local s = stackPlane(d, flat, dir)
            local v = P.rayToWall(from, dir, s.grid, REACH_CM)
            local clear = v and dist2(v) <= dist2(los)
            local up, down = clear and v.z >= level, clear and v.z < flat.z
            if cross then
                -- From above, looking down: the aimed point is where the aim crosses the level (walls standing on it
                -- don't matter: the floor under them still counts).
                if G.groundBelow(st, { x = cross.x, y = cross.y, z = level + 50 }, d.top + 300) then
                    plane, hit = d.flat, cross
                elseif down then -- over a drop, under the clicked piece (0.2.0 stayed horizontal: the user, 2026-12-03)
                    plane, hit = s, v
                else
                    plane, hit = d.flat, cross -- the level reaching out over the drop
                end
            elseif up or down then
                plane, hit = s, v -- from below the level or looking up: the air above or under the clicked piece
            elseif los and los.z <= level + 50 and los.z >= level - d.top - 250 then
                plane, hit = d.flat, los -- from below the level: ground on it (a foundation started in a hollow)
            else
                -- The sky, something above the level, or ground far below.
                if v and (v.z >= level or dist2(v) <= dist2(los)) then
                    plane, hit = s, v
                elseif los and los.z <= level + 50 then
                    plane, hit = d.flat, los -- ground far below, short of the clicked piece's row: the cell under it
                end
            end
        end
        if not hit then return end
        if plane.grid ~= d.grid then -- switched planes: plan on the other one
            if plane.name and not plane.logged then
                plane.logged = true
                G.log('drag: vertical plane (' .. plane.name .. ')')
            end
            d.grid, d.occupied, d.claim, d.i, d.j = plane.grid, plane.occupied, plane.claim, nil, nil
        end
    else
        hit = (d.grid.slope and P.rayToSlope or P.rayToWall)(from, dir, d.grid, REACH_CM) or G.lineOfSight(st, from, dir, REACH_CM)
    end
    if not hit then return end
    local i, j = P.cellOf(d.grid, hit, true)
    if d.kind == 'column' then i = 0 end -- a stack, never a row
    -- Plan again when the aimed cell changes, when new resource amounts arrive, and twice a second anyway.
    local now = os.clock()
    if i ~= d.i or j ~= d.j or (d.plannedAt or 0) < G.availableAt or now - (d.plannedAt or 0) > 0.5 then
        d.i, d.j = i, j
        replan(st)
    end
end

-- ---- letting go: build the area ----------------------------------------------------------------------------------
local function release(st)
    local d = drag
    drag = nil
    if not d or d.pending or not d.armed or not d.build then return end -- a plain click: its piece is all
    local items = {}
    for _, c in ipairs(d.build) do
        items[#items + 1] = { c = c, at = P.cellAt(d.grid, c.i, c.j) }
    end
    if #items == 0 then
        Preview.hideAll()
        local why = P.describe(d.skipped)
        if why ~= '' then G.say('DragBuild: nothing more to build (' .. why .. ').') end
        return
    end
    queue = { d = d, items = items, placed = 0, failed = {}, skipped = 0, unconnected = 0, startTick = G.tick }
end

local function finish(why)
    local q = queue
    queue = nil
    Preview.hideAll()
    local parts = { string.format('DragBuild: built %d of %d', q.placed + 1, #q.items + 1) } -- + the click's own piece
    local refused = {}
    for code, n in pairs(q.failed) do refused[#refused + 1] = n .. ' ' .. (REFUSALS[code] or ('refused (' .. tostring(code) .. ')')) end
    table.sort(refused)
    if #refused > 0 then parts[#parts + 1] = 'refused: ' .. table.concat(refused, ', ') end
    if q.skipped > 0 then q.d.skipped.occupied = (q.d.skipped.occupied or 0) + q.skipped end
    local skipped = P.describe(q.d.skipped)
    if q.unconnected > 0 then
        skipped = (skipped ~= '' and (skipped .. ', ') or '') .. q.unconnected .. ' not connected to anything built'
    end
    if skipped ~= '' then parts[#parts + 1] = 'left out: ' .. skipped end
    if why then parts[#parts + 1] = why end
    G.say(table.concat(parts, '. ') .. '.')
end

-- A piece the player built themselves since the area was released (a click while it waited), at this cell.
local function builtByPlayer(q, at)
    for _, n in ipairs(G.recentNative) do
        if n.tick >= q.startTick and math.abs(n.z - at.z) < 100 and (n.x - at.x) ^ 2 + (n.y - at.y) ^ 2 < 100 ^ 2 then
            return true
        end
    end
    return false
end

-- The cells that can be built now: not done, touching a piece built before this frame (the start, earlier cells, or
-- anything already standing there), in build order. Cells of the plan whose neighbours were all left out (or refused)
-- never get here; a batch of these never depends on itself, so its order is free.
-- Walls are built bottom-up: a cell above the bottom row waits for the piece under it; the bottom row grows along the
-- line from the start (each sits on the foundations' edge, where the game offers it).
local function frontier(q)
    local list, occ, vertical = {}, q.d.occupied, q.d.grid.vertical
    for _, item in ipairs(q.items) do
        if not item.done then
            local i, j = item.c.i, item.c.j
            local ready
            if vertical and j > 0 then
                ready = occ[i .. ',' .. (j - 1)]
            elseif vertical and j < 0 then -- a stack built downwards hangs from the piece above
                ready = occ[i .. ',' .. (j + 1)]
            elseif vertical then
                ready = occ[(i + 1) .. ',' .. j] or occ[(i - 1) .. ',' .. j]
            else
                for _, n in ipairs(P.neighbours(q.d.grid, i, j)) do ready = ready or occ[n[1] .. ',' .. n[2]] end
            end
            if ready then
                list[#list + 1] = item
            end
        end
    end
    return list
end

local function build(st)
    local q = queue
    if not st.brush or G.mode(st) ~= 0 then return finish('stopped: the build menu was closed') end
    -- Cells the player has built since (a click while the area waited) are done, not sent again.
    local left = 0
    for _, item in ipairs(q.items) do
        if not item.done and builtByPlayer(q, item.at) then
            item.done, q.skipped = true, q.skipped + 1
            q.d.occupied[key(item.c)] = true
        end
        if not item.done then left = left + 1 end
    end
    if left == 0 then return finish() end
    local front = frontier(q)
    if #front == 0 then -- the rest touches nothing built: it can't be attached
        q.unconnected = left
        return finish()
    end
    local batch = {}
    for n = 1, math.min(PER_FRAME, #front) do batch[n] = front[n] end
    -- The game takes a piece only while its own preview is snapped and could be placed where it stands (G.snapBrush).
    -- Snap it onto a frontier cell: preferably one after this batch (it stays free this frame), else one of the batch,
    -- sent last so the preview never stands on a piece built in this frame.
    local snapped, whys = false, {}
    local candidates = {}
    for n = #batch + 1, math.min(#front, #batch + 3) do candidates[#candidates + 1] = { item = front[n] } end
    for n = 1, #batch do candidates[#candidates + 1] = { item = batch[n], index = n } end
    for _, cand in ipairs(candidates) do
        local ok, why = G.snapBrush(st, cand.item.at, q.d.top)
        if ok then
            snapped = true
            if cand.index then
                local item = table.remove(batch, cand.index) -- (two statements: a one-line move leaves a hole)
                batch[#batch + 1] = item
            end
            break
        end
        whys[#whys + 1] = string.format('(%d,%d) %s', cand.item.c.i, cand.item.c.j, tostring(why))
    end
    if snapped then
        q.lastWhy = nil
    elseif valid(call(function() return st.bh.m_SnappedToBuildable end)) then
        -- the player's own aim has the preview snapped: send in order
    else
        if not q.waiting then
            q.waiting = true
            G.say('DragBuild: aim at your building to finish (' .. left .. ' to go).')
        end
        -- Why the preview can't be snapped: when the reasons change, at most once a second.
        local now = os.clock()
        local reasons = table.concat(whys, '; ')
        if reasons ~= q.lastWhy and now - (q.loggedAt or 0) >= 1 then
            q.loggedAt, q.lastWhy = now, reasons
            local me = G.pawnAt(st)
            G.log(string.format('waiting: no frontier cell could be snapped (%d of %d tried, player at %s): %s', #whys,
                #front, me and string.format('(%.0f, %.0f, %.0f)', me.x, me.y, me.z) or '?', reasons:gsub('\n.*', '')))
        end
        return
    end
    q.waiting = false
    -- The batch's previews go first: the game's overlap check must not meet them, and the real pieces take their
    -- place in the same frame (a player standing on one lands on the piece).
    local inBatch, rest = {}, {}
    for _, item in ipairs(batch) do inBatch[item] = true end
    for _, item in ipairs(q.items) do
        if not item.done and not inBatch[item] then rest[#rest + 1] = item.at end
    end
    Preview.show(st, rest, q.d.mesh)
    G.withoutRangeCheck(st, function()
        for _, item in ipairs(batch) do
            item.done = true
            local r = G.addModule(st, q.d.building, q.d.row, item.at, ORIGIN)
            if r == 'placed' then
                q.placed = q.placed + 1
                q.d.occupied[key(item.c)] = true
            else
                q.failed[r] = (q.failed[r] or 0) + 1
                if r == 116 then -- out of materials: the rest can't be paid either
                    for _, other in ipairs(q.items) do
                        if not other.done then other.done, q.failed[r] = true, q.failed[r] + 1 end
                    end
                    break
                end
            end
        end
    end)
end

-- ---- every frame -------------------------------------------------------------------------------------------------
local function frame()
    G.tick = G.tick + 1
    -- mod.ini changed on disk (any menu: Mod Settings, NBS Settings, an editor): apply it within 2 s, whether or not
    -- the menu's own notice arrived (the user, 2026-12-03: "settings don't seem to be applying").
    local clock = os.clock()
    if clock - (app.fileCheckedAt or 0) >= 2 then
        app.fileCheckedAt = clock
        local onDisk = Settings.describe(Settings.parse(Settings.read(ROOT .. '/mod.ini')))
        if onDisk ~= app.fileSeen then app.applySettings() end
    end
    local st = G.state()
    if G.worldChanged then -- a new world: everything kept belonged to the old one
        G.worldChanged = false
        drag, queue, pawnAddr, hiddenBrush = nil, nil, nil, nil
        Preview.forget()
        Fly.forget()
    end
    if not st then return end
    local addr = call(function() return st.pawn:GetAddress() end)
    if addr ~= pawnAddr then -- a new body (respawn): its flight state starts over
        if pawnAddr then Fly.forget() end
        pawnAddr = addr
    end
    if not DEV_KINDS then
        if cfg.oneClick then G.oneClick(st) end
        Fly.update(st)
    end
    local down = G.keyDown(st, 'LeftMouseButton')
    if down and not lmbWas then onPress(st) end
    if drag then
        if not st.brush or G.mode(st) ~= 0 then
            cancel('the build preview went away')
        elseif drag.pending then
            begin(st)
        elseif down then
            if not drag.armed and os.clock() - drag.pressedAt >= cfg.holdMs / 1000 then arm(st) end
            if drag.armed then
                hideBrush(st, true)
                follow(st)
            end
        end
    end
    if lmbWas and not down then
        release(st)
        hideBrush(st, false)
    end
    lmbWas = down
    if queue then build(st) end
end

local errors = 0
app.loop = LoopInGameThreadWithDelay(1, function()
    if not app.on then return end
    local ok, err = pcall(frame)
    if not ok then
        errors = errors + 1
        if errors <= 5 or errors % 1000 == 0 then G.log('error (' .. errors .. '): ' .. tostring(err)) end
    end
end)
G.start()

-- ---- settings ----------------------------------------------------------------------------------------------------
-- mod.ini changed (the launcher's gear before a start, or Mod Settings during play, which writes the file then calls
-- this): read it again and apply it at once. values: a table of mod.ini texts instead of the file (the tests).
function app.applySettings(values)
    local was = cfg
    cfg = Settings.parse(values or Settings.read(ROOT .. '/mod.ini'))
    if not values then app.fileSeen = Settings.describe(cfg) end -- (the watcher compares the file with this)
    Fly.configure(cfg)
    if was.oneClick and not cfg.oneClick and not DEV_KINDS then G.restoreTimers() end -- on again: the next frame
    G.log('settings: ' .. Settings.describe(cfg))
    return true
end
if not DEV_KINDS then -- (a development copy beside the installed mod leaves the menu entry to it)
    pcall(function()
        app.settingsLink = dofile(DIR .. '/mod_settings_link.lua').start({ id = 'DragBuild', root = ROOT, log = G.log,
            onApply = function() return app.applySettings() end })
    end)
end

-- True while a drag, a build or a flight is going on: a development reload waits for this to be false (a reload stops
-- the running instance, which would drop a flying player and abandon an area half built).
function app.busy() return drag ~= nil or queue ~= nil or Fly.flying() end

-- What the drag or the area being built looks like now (for DevBridge: `return _G.DragBuildApp.debug()`).
function app.debug()
    if queue then
        local q, left = queue, 0
        for _, item in ipairs(q.items) do if not item.done then left = left + 1 end end
        local front, f = frontier(q), {}
        for n = 1, math.min(6, #front) do
            local it = front[n]
            f[n] = string.format('(%d,%d) at (%.0f, %.0f, %.0f)', it.c.i, it.c.j, it.at.x, it.at.y, it.at.z)
        end
        return string.format('area: %d left, %d placed, frontier %d: %s | start (%.0f, %.0f, %.0f) yaw %.1f top %.0f | %s',
            left, q.placed, #front, table.concat(f, ', '), q.d.grid.x, q.d.grid.y, q.d.grid.z, q.d.yaw, q.d.top,
            tostring(q.lastWhy))
    end
    if drag then return 'dragging: armed ' .. tostring(drag.armed) .. ', cells planned ' .. tostring(drag.build and #drag.build) end
    return 'idle'
end

function app.stop()
    app.on = false
    if app.loop then
        pcall(CancelDelayedAction, app.loop)
        app.loop = nil
    end
    G.stopHooks()
    G.restoreTimers()
    pcall(Fly.stop, G.state())
    pcall(Preview.destroyAll)
    pcall(hideBrush, nil, false)
    if app.settingsLink then pcall(function() app.settingsLink:cancel() end) end
    drag, queue = nil, nil
    G.log('stopped')
end

G.log(app.version .. ' ready: one-click building, drag foundations, floors, walls, doors and railings, '
    .. G.keyText(cfg.flyKey) .. ' to fly inside your claims; native bridge '
    .. (G.native and 'present' or 'MISSING (areas then wait for the player to aim at the building)'))
G.log('settings: ' .. Settings.describe(cfg))
