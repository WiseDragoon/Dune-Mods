-- Building grid 1.1 (dune-mods; ours, free to copy and change). The canonical copy is shared/building_grid.lua; WiseCore carries it in
-- Scripts/shared and a mod loads it with dofile(NativeSharedFolder() .. '/building_grid.lua') (Elevator/Scripts/game.lua, Portals/Scripts/main.lua).
-- It was the Elevator's own grid code (2026-12-11); 1.1 (2026-12-13) gave the Elevator the rest of what it reads from the pieces.
--
-- Where a building's floor tiles are (UE4SS, game thread only): grid(p, ctx, ignore) is the tile under p ({ x, y, yaw }: its
-- middle and the building's angle, plus `tri` for a triangle floor), floorAt(p, ctx, ignore) the flat floor at p's own (x, y).
-- STEP is a tile (cm). meshKind(mesh) says what a building piece is by the size of its mesh, instanceYaw(transform) the angle of one of
-- its instances, components(actor, classPath) the live components of a class on an actor (the Elevator uses all three). forget() drops what was
-- learnt (a new world).
-- Nothing here keeps a UObject between frames.
--
-- RULE: check valid(o) before using any object from a property or a lookup (a UFunction call on a null object raises a Lua
-- error, but UE4SS's own methods dereference it and crash the game, and pcall cannot catch that).
local G = {}

G.STEP = 512 -- building grid cell (cm): pieces sit on multiples of it from the building actor's origin

local function call(f)
    local ok, v = pcall(f)
    if ok then return v end
    return nil
end

local function valid(o) -- a live UObject (UE4SS userdata, or a test double with IsValid)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end

local function components(actor, classPath)
    local list = {}
    local cls = StaticFindObject(classPath)
    for _, e in ipairs(call(function() return actor:K2_GetComponentsByClass(cls) end) or {}) do
        local c = call(function() return e:get() end)
        if valid(c) then list[#list + 1] = c end
    end
    return list
end
G.components = components

-- ---- the building grid ------------------------------------------------------------------------------------------
-- A building's grid runs through the middle of its tiles, along its axes. Where the middle is, is told by a tile-sized
-- piece whose pivot is in its middle: floors, foundations, stairs, ramps (400 to 600 cm each way). Not by:
-- - the building actor's origin: the game keeps a base as building actors anchored on 100 m squares of the map, and
--   only the anchors in the base's first square are on its grid (the next square's are 0.23 x 0.39 tiles off it on
--   the user's base, 2026-12-02: a platform built there got its console and car beside the tiles, 0.12.0);
-- - a bigger piece's pivot (the Carthag floors': on a tile corner) or a wall's (on a side): the preview of 0.13.0 put
--   consoles half a tile off, on the tile lines, on the user's Carthag floor (2026-12-02).
local KISMET, BUILDING_CLASS = '/Script/Engine.Default__KismetSystemLibrary', '/Script/DuneSandbox.BuildingBase'
local NO_COLOUR = { R = 0, G = 0, B = 0, A = 0 }
local TILE_MIN, TILE_MAX, TILE_OFF = 400, 700, 64 -- cm: a tile's length, and how far a pivot may be off its middle
local WEDGE_OFF = 20                                -- cm: how far a triangle's bounds may be off the shape (measured: 16 meshes within 4)
local THIN = 150                                   -- cm: a wall's thickness at most, a pillar's size
local GRID_S = 10                                  -- s: a building's grid is looked up again after this long
local NEARBY_CM = 15000                            -- another building of the base is looked at this close
local kinds, grids = {}, {}                        -- by mesh address: its kind; by building address: its grid

-- Forget what was learnt of the meshes and buildings (a new world).
function G.forget() kinds, grids = {}, {} end

-- What a building piece is, by the size of its mesh (its pivot in its middle along it): 'tile' (a tile each way:
-- floors, foundations, stairs), 'wedge' (a triangle floor or foundation, equilateral, a tile a side), 'wall' (a tile
-- long and thin: walls, windows, doors, railings), 'pillar' (thin each way), or false (anything else: bigger floors, half ramps, wide door frames...). Measured: the Atreides floor is
-- 523 x 525 cm, the Smuggler foundation 659 x 658 (its sides flare past its 512 cm cell), the Choam Level 2 foundation
-- wedge (a triangle) 509 x 442 with its pivot 73 cm off the middle: not a tile.
local function meshKind(mesh)
    local k = mesh:GetAddress()
    if kinds[k] == nil then
        kinds[k] = call(function()
            local b = mesh:GetBoundingBox()
            local sx, sy = b.Max.X - b.Min.X, b.Max.Y - b.Min.Y
            local cx, cy = math.abs(b.Max.X + b.Min.X) / 2, math.abs(b.Max.Y + b.Min.Y) / 2
            local function tile(n) return n >= TILE_MIN and n <= TILE_MAX end
            -- a triangle: its sides as long as a tile, its height 0.866 of that, its pivot in its middle (a third of
            -- the height from its base: the bounds' middle is height / 6 off the pivot, toward the apex, which is -Y)
            local mx, my = (b.Max.X + b.Min.X) / 2, (b.Max.Y + b.Min.Y) / 2
            if tile(sx) and sy >= 0.82 * sx and sy <= 0.91 * sx and math.abs(mx) < WEDGE_OFF
                and math.abs(-my - sy / 6) < WEDGE_OFF then
                return 'wedge'
            end
            if tile(sx) and tile(sy) and cx < TILE_OFF and cy < TILE_OFF then return 'tile' end
            if (tile(sx) and sy < THIN and cx < TILE_OFF) or (tile(sy) and sx < THIN and cy < TILE_OFF) then return 'wall' end
            if sx < THIN and sy < THIN then return 'pillar' end
            return false
        end) or false
    end
    return kinds[k]
end
local function tileSized(mesh) return meshKind(mesh) == 'tile' end
G.meshKind = meshKind

-- The middle of a tile of building b ({ x, y }): one of its tile-sized pieces, or nil if it has none.
local function tileOf(b, now)
    local k = b:GetAddress()
    local g = grids[k]
    if g and now - g.t < GRID_S then return g.at end
    local at = nil
    for _, comp in ipairs(components(b, '/Script/DuneSandbox.DuneInstancedBuildingComponent')) do
        local mesh = call(function() return comp.StaticMesh end)
        if valid(mesh) and tileSized(mesh) and (call(function() return comp:GetInstanceCount() end) or 0) > 0 then
            local t = {}
            if call(function() return comp:GetInstanceTransform(0, t, true) end) and t.Translation then
                at = { x = t.Translation.X, y = t.Translation.Y }
                break
            end
        end
    end
    grids[k] = { at = at, t = now }
    return at
end

-- The middle of the cell of the grid through `at` (turned by yaw degrees) that p is in. `at` is a tile of the building, but not always
-- the one under p: for a piece that is not tile-sized (the observer foundation, 541 x 737 cm) the building's first tile is all that is
-- known, and it can be tens of metres away (Portals put its pillars there, 2026-12-17). The pieces of a building sit on one grid, so the
-- cell under p is found by counting whole tiles from it.
local function cellAt(at, yaw, p)
    local r = math.rad(yaw)
    local c, s = math.cos(r), math.sin(r)
    local dx, dy = p.x - at.x, p.y - at.y
    local i = math.floor((dx * c + dy * s) / G.STEP + 0.5)
    local j = math.floor((-dx * s + dy * c) / G.STEP + 0.5)
    return { x = at.x + (i * c - j * s) * G.STEP, y = at.y + (i * s + j * c) * G.STEP }
end

-- The yaw (degrees) of a piece's instance transform, from its rotation quaternion, or nil.
local function instanceYaw(t)
    local q = t.Rotation
    local x, y, z, w = call(function() return q.X end), call(function() return q.Y end), call(function() return q.Z end),
        call(function() return q.W end)
    if type(x) ~= 'number' or type(y) ~= 'number' or type(z) ~= 'number' or type(w) ~= 'number' then return nil end
    return math.deg(math.atan(2 * (w * z + x * y), 1 - 2 * (y * y + z * z)))
end
G.instanceYaw = instanceYaw

-- The building grid at p: { x, y, yaw } (x, y: a tile's middle) and whether a building is under p. Found from the
-- building piece under p (a line trace down from 50 cm over p, through anything that is not a building: `ignore`,
-- and up to 8 more): that piece if it is tile-sized, else the tile of the building's grid that p is in (counted from a tile-sized
-- piece of its building, else of another building of its yaw nearby, else from its building's origin). ctx: an object of the world (the trace's context). With no building
-- under p: given maxDist, the nearest building within it (sideways) and false; else nil.
-- A triangle floor under p adds `tri` to the answer: { x, y, yaw } of that triangle (its middle, and its own yaw: a
-- triangle has no grid to be off). The rest of the answer is as for any other piece, so square cars and consoles keep
-- the grid they had.
-- A piece under p gives its own yaw when it is turned off its building's grid (a multiple of 90 degrees from the
-- building's yaw): in a base of squares and triangles each square stands at its own angle, 30 degrees from the next
-- (measured on the user's base, 2026-12-09: one building, its squares at 170, 140, 110, 50 and 20 degrees). The
-- pieces' own place is no use there: another tile of the building is on another grid.
function G.grid(p, ctx, ignore, maxDist)
    local kismet, buildingClass = StaticFindObject(KISMET), StaticFindObject(BUILDING_CLASS)
    local now = os.clock()
    if valid(kismet) and valid(buildingClass) and valid(ctx) then
        local skip = { table.unpack(ignore or {}) }
        for _ = 1, 8 do
            local hit = {}
            local struck = call(function()
                return kismet:LineTraceSingle(ctx, { X = p.x, Y = p.y, Z = p.z + 50 }, { X = p.x, Y = p.y, Z = p.z - 400 }, 0,
                    false, skip, 0, hit, true, NO_COLOUR, NO_COLOUR, 0)
            end)
            local actor = struck == true and call(function() return hit.HitObjectHandle.Actor:Get() end)
            if not valid(actor) then break end
            if call(function() return actor:IsA(buildingClass) end) == true then
                local yaw = call(function() return actor:K2_GetActorRotation().Yaw end)
                if type(yaw) ~= 'number' then break end
                local comp = call(function() return hit.Component:Get() end)
                local mesh = valid(comp) and call(function() return comp.StaticMesh end)
                local item, t = call(function() return hit.Item end), {}
                local tri = nil -- the triangle floor hit, for a car made of triangles
                if valid(mesh) and meshKind(mesh) == 'wedge' and type(item) == 'number' and item >= 0
                    and call(function() return comp:GetInstanceTransform(item, t, true) end) and t.Translation then
                    local own = instanceYaw(t)
                    if own then tri = { x = t.Translation.X, y = t.Translation.Y, yaw = own % 360 } end
                end
                if valid(mesh) and tileSized(mesh) and type(item) == 'number' and item >= 0
                    and call(function() return comp:GetInstanceTransform(item, t, true) end) and t.Translation then
                    local own = instanceYaw(t)
                    if own and math.abs((own - yaw + 45) % 90 - 45) >= 0.5 then yaw = own % 360 end
                    return { x = t.Translation.X, y = t.Translation.Y, yaw = yaw }, true
                end
                local at = tileOf(actor, now)
                if not at then -- a building of walls or big floors only: another of the base (same grid, same yaw)
                    for _, b in ipairs(FindAllOf('BP_DuneBuildingBase_C') or {}) do
                        local l = valid(b) and call(function() return b:K2_GetActorLocation() end)
                        local by = l and call(function() return b:K2_GetActorRotation().Yaw end)
                        if by and (l.X - p.x) ^ 2 + (l.Y - p.y) ^ 2 <= NEARBY_CM ^ 2
                            and math.abs((by - yaw + 45) % 90 - 45) < 0.5 then
                            at = tileOf(b, now)
                            if at then break end
                        end
                    end
                end
                if not at then
                    local l = call(function() return actor:K2_GetActorLocation() end)
                    at = l and { x = l.X, y = l.Y }
                end
                if at then
                    at = cellAt(at, yaw, p)
                    return { x = at.x, y = at.y, yaw = yaw, tri = tri }, true
                end
                break
            end
            skip[#skip + 1] = actor
        end
    end
    if not maxDist then return nil end
    local best, bestD = nil, maxDist * maxDist
    for _, b in ipairs(FindAllOf('BP_DuneBuildingBase_C') or {}) do
        local l = valid(b) and call(function() return b:K2_GetActorLocation() end)
        local r = l and call(function() return b:K2_GetActorRotation() end)
        if l and r then
            local d2 = (l.X - p.x) ^ 2 + (l.Y - p.y) ^ 2
            if d2 <= bestD then
                local at = tileOf(b, now) or { x = l.X, y = l.Y }
                best, bestD = { x = at.x, y = at.y, yaw = r.Yaw }, d2
            end
        end
    end
    if best then return best, false end
    return nil
end

-- The floor at p's own (x, y): a line trace straight down from `above` cm over p.z to `below` cm under it (50 and 100 by
-- default), through `ignore` only. Returns { z, nz } of the building surface it hits first (nz: the normal's up part, 1 for a
-- flat floor); nil when the first thing hit is not a building (a chest, a table, a crate, the player: not a floor, and
-- the second value is its class name) or when nothing is hit.
function G.floorAt(p, ctx, ignore, above, below)
    local kismet, buildingClass = StaticFindObject(KISMET), StaticFindObject(BUILDING_CLASS)
    if not (valid(kismet) and valid(buildingClass) and valid(ctx)) then return nil end
    local hit = {}
    local struck = call(function()
        return kismet:LineTraceSingle(ctx, { X = p.x, Y = p.y, Z = p.z + (above or 50) }, { X = p.x, Y = p.y, Z = p.z - (below or 100) }, 0,
            false, ignore or {}, 0, hit, true, NO_COLOUR, NO_COLOUR, 0)
    end)
    local actor = struck == true and call(function() return hit.HitObjectHandle.Actor:Get() end)
    if not valid(actor) then return nil end
    if call(function() return actor:IsA(buildingClass) end) ~= true then
        local cls = call(function() return actor:GetClass() end)
        return nil, valid(cls) and call(function() return cls:GetFName():ToString() end) or 'something'
    end
    local at, n = call(function() return hit.ImpactPoint end), call(function() return hit.ImpactNormal end)
    local z, nz = at and call(function() return at.Z end), n and call(function() return n.Z end)
    if type(z) == 'number' and type(nz) == 'number' then return { z = z, nz = nz } end
    return nil
end

return G
