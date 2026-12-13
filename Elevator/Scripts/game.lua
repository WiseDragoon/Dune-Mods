-- Game access for the elevator (UE4SS, game thread only). Nothing here keeps a UObject between frames: callers keep
-- object paths (StaticFindObject on a live path is cheap; on a stale one it is slow, see MODDING-NOTES) or compare
-- addresses.
--
-- RULE: check valid(o) before using any object you got from a property or a lookup. UFunction calls on a null
-- object raise a Lua error, but UE4SS's own methods (GetFName, GetFullName, property reads...) dereference it and
-- crash the game, and pcall cannot catch that. 0.2.0 crashed on load this way: StaticMesh:GetFName() on a Movable
-- StaticMeshActor whose mesh was not set yet (access violation reading 0x18, the UObject's name).
local G = {}

G.STEP = 512 -- building grid cell (cm): pieces sit on multiples of it from the building actor's origin

local function call(f)
    local ok, v = pcall(f)
    if ok then return v end
    return nil
end
G.call = call

local function valid(o) -- a live UObject (UE4SS userdata, or a test double with IsValid)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end
G.valid = valid

-- "Class /Path.To:Obj" -> "/Path.To:Obj", for StaticFindObject.
function G.pathOf(o) return o:GetFullName():match('^%S+ (.+)$') end

-- The object at path, or nil. Only for objects that should still exist: a miss costs tens of ms.
function G.find(path)
    if path == nil then return nil end
    local o = StaticFindObject(path)
    if valid(o) then return o end
    return nil
end

-- A game asset (mesh, sound event), loaded if needed, or nil. LoadAsset returns at once when the asset is loaded and
-- takes ~3 ms when it is not (assets nothing uses are garbage collected), where a StaticFindObject miss costs ~34 ms.
local function asset(path)
    local a = call(function() return LoadAsset(path) end)
    if valid(a) then return a end
    return nil
end

function G.player()
    local pc = FindFirstOf('PlayerController')
    if not valid(pc) then return nil end
    local pawn = call(function() return pc:K2_GetPawn() end)
    if not valid(pawn) then return nil end
    return pc, pawn
end

function G.location(actor)
    local l = actor:K2_GetActorLocation()
    return { x = l.X, y = l.Y, z = l.Z }
end

-- The world the pawn is in, as an address (compare only).
function G.worldKey(pawn)
    local w = call(function() return pawn:GetWorld() end)
    if valid(w) then return w:GetAddress() end
    return nil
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

-- A destroyed actor leaves the world at once but stays listed (and "valid") until the next garbage collection.
local function destroyed(a) return call(function() return a.bActorIsBeingDestroyed end) == true end

-- A piece's building type (its placeable row): WiseCore pieces share their base's class, their row tells them apart.
function G.rowOf(a) return call(function() return a.m_BuildingType.Name:ToString() end) end

-- Placed pieces of a class whose building type is one of `rows` (a set: { [row] = true }), skipping the build-mode
-- hologram, the build brush's hidden preview (owned by the PlaceableBrush, parked at 0,0,-5000), dismantled pieces
-- awaiting garbage collection and the class default. Each: { key = address, row, x, y, z, yaw (the piece as placed),
-- actor }. `actor` is a UObject: use it in the same frame only, never keep it.
function G.pieces(className, rows)
    local list = {}
    for _, a in ipairs(FindAllOf(className) or {}) do
        local row = valid(a) and a:GetFName():ToString():sub(1, 9) ~= 'Default__' and not destroyed(a) and G.rowOf(a)
        if row and rows[row] and call(function() return a.m_bIsHologram end) ~= true
            and call(function() return a.bHidden end) ~= true then
            local l = call(function() return a:K2_GetActorLocation() end)
            local r = call(function() return a:K2_GetActorRotation() end)
            if l and r then
                list[#list + 1] = { key = a:GetAddress(), row = row, x = l.X, y = l.Y, z = l.Z, yaw = r.Yaw, actor = a }
            end
        end
    end
    return list
end

-- The piece's console model: the StaticMeshComponent showing the console mesh (decal components also count as
-- static mesh components, so the first one is not reliable).
-- The console model is the BeneT recruitment console since 0.7 (the CHOAM exchange console before; both names are
-- still recognised).
local CONSOLE_NAMES = { SM_Arch_BeneT_RecruitmentCinematic_Console_01 = true, SM_Env_Prop_Choam_Exchange_Console = true }
function G.model(actor)
    for _, c in ipairs(components(actor, '/Script/Engine.StaticMeshComponent')) do
        local m = call(function() return c.StaticMesh end)
        if valid(m) and CONSOLE_NAMES[call(function() return m:GetFName():ToString() end) or ''] then return c end
    end
    return nil
end

-- The BeneT console has a button on its top and no collision of its own. Both are added to the piece at runtime, as
-- components attached to its model, so they follow the model when it snaps or rides a car: the button, and a box the
-- size of the console with the model's own collision profile (PlaceableStructure: solid, and what the construction
-- tool aims at). Components added this way are not saved; the scan adds them again after every load. The button's
-- height was set in game with the user (2026-11-27); the box is the console's bounds (50 x 84 x 111 cm, its middle
-- 2.1 cm to -Y). A call console has one button (call); a car's console two side by side (up and down), 18 cm apart
-- along the model's X (the button is 12 cm wide). The console's panel faces its Y axis, so they read left to right
-- from the panel's side (chosen in game, 2026-11-27).
local BUTTON = '/Game/Dune/Environment/Props/Neut/Buttons/Meshes/SM_Env_Prop_Neut_Button_03.SM_Env_Prop_Neut_Button_03'
local BUTTON_NAME = BUTTON:match('%.([^.]+)$')
local BUTTONS = {
    call = { { X = 0, Y = -2.1, Z = 113.9 } },
    car = { { X = -9, Y = -2.1, Z = 113.9 }, { X = 9, Y = -2.1, Z = 113.9 } },
}
local BOX_AT, BOX_EXTENT = { X = 0, Y = -2.1, Z = 55.4 }, { X = 25, Y = 42.2, Z = 55.5 }
local NO_TURN = { Pitch = 0, Yaw = 0, Roll = 0 }
local IDENTITY = { Translation = { X = 0, Y = 0, Z = 0 }, Rotation = { X = 0, Y = 0, Z = 0, W = 1 }, Scale3D = { X = 1, Y = 1, Z = 1 } }

local function addPart(actor, classPath, model, at)
    local cls = StaticFindObject(classPath)
    local c = valid(cls) and call(function() return actor:AddComponentByClass(cls, true, IDENTITY, false) end) or nil
    if not valid(c) then return nil end
    c:K2_AttachToComponent(model, NAME_None, 0, 0, 0, false) -- keep relative: the offset below is in the model's frame
    c:K2_SetRelativeLocationAndRotation(at, NO_TURN, false, {}, false)
    return c
end

-- Adds the buttons (kind: 'call' or 'car') and the box to a piece whose model is the BeneT console, unless they are
-- there (a button marks them all). Returns true when it added them.
function G.fitConsole(actor, model, kind)
    local m = call(function() return model.StaticMesh end)
    if not (valid(m) and call(function() return m:GetFName():ToString() end) == 'SM_Arch_BeneT_RecruitmentCinematic_Console_01') then
        return false
    end
    for _, c in ipairs(components(actor, '/Script/Engine.StaticMeshComponent')) do
        local cm = call(function() return c.StaticMesh end)
        if valid(cm) and call(function() return cm:GetFName():ToString() end) == BUTTON_NAME then return false end
    end
    local mesh = asset(BUTTON)
    if not mesh then return false end
    for _, at in ipairs(BUTTONS[kind] or BUTTONS.call) do
        local button = addPart(actor, '/Script/Engine.StaticMeshComponent', model, at)
        if not button then return false end
        button:SetStaticMesh(mesh)
    end
    local box = addPart(actor, '/Script/Engine.BoxComponent', model, BOX_AT)
    if box then
        box:SetBoxExtent(BOX_EXTENT, true)
        local profile = call(function() return model:GetCollisionProfileName() end)
        box:SetCollisionProfileName(profile or FName('PlaceableStructure'), true)
    end
    return true
end

-- Decals the base piece painted on its own model (a crate's labels) would float around the console: hidden. The scan runs this for every
-- piece, and a decal that is still visible is hidden again by the next one. The hiding is done after the loop and in a protected call: the one
-- scan error seen (2026-12-13, the first scan after a car was placed) was this loop dying, "bad argument #2 to 'for iterator' (number expected,
-- got UObject)", with the game call made inside it; the cause was not found, so no game call is made in the loop any more.
function G.hideDecals(actor)
    local shown = {}
    for _, c in ipairs(components(actor, '/Script/Engine.StaticMeshComponent')) do
        if call(function() return c:GetClass():GetFName():ToString() end) == 'StaticMeshDecalsComponent'
            and call(function() return c:IsVisible() end) then
            shown[#shown + 1] = c
        end
    end
    for i = 1, #shown do call(function() shown[i]:SetVisibility(false, true) end) end
end

-- ---- prompts: the piece's InteractableBaseComponent (the game's "E Use / F Manage" box) --------------------------
function G.prompt(actor)
    local c = call(function() return actor.m_InteractionsComponent end)
    if valid(c) then return c end
    return nil
end

-- The name set in Manage > General Settings, or '' when never renamed (the game keeps "##<row>" until then).
function G.customName(actor)
    local s = call(function() return actor.m_PlaceableDisplayCustomName:ToString() end) or ''
    if s:sub(1, 2) == '##' then return '' end
    return s
end

-- Sets the prompt lines (interaction classes, in order) unless they are already those, and room for all of them
-- before the game folds them into its wheel.
function G.setPrompts(comp, classes)
    local list = call(function() return comp.m_InteractionList end)
    if list == nil then return end
    local same = call(function() return list:GetArrayNum() end) == #classes
    if same then
        for i, k in ipairs(classes) do
            local cur = call(function() return list[i]:get() end) or call(function() return list[i] end)
            if not (valid(cur) and cur:GetAddress() == k:GetAddress()) then same = false break end
        end
    end
    if not same then
        list:Empty()
        for i, k in ipairs(classes) do list[i] = k end
    end
    if (call(function() return comp.m_MaxNumInteractionsWithoutWheel end) or 0) < #classes then
        comp.m_MaxNumInteractionsWithoutWheel = #classes
    end
end

-- The prompt's title line.
function G.setHeader(comp, text)
    if call(function() return comp.m_InteractableDisplayName:ToString() end) ~= text then
        comp.m_InteractableDisplayName = FText(text)
    end
end

-- Keeps the prompt box with the model (KeepRelative: same offset from the model as it had from the piece), so the
-- prompt is where the console is: snapped, or riding a car.
function G.followModel(comp, model)
    if not (valid(comp) and valid(model)) then return end
    local parent = call(function() return comp:GetAttachParent() end)
    if valid(parent) and parent:GetAddress() == model:GetAddress() then return end
    comp:K2_AttachToComponent(model, NAME_None, 0, 0, 0, false)
end

-- ---- a placed piece's model (the console). Only the model moves; the piece itself stays where it was placed, so
-- the save and the construction tool are unaffected (the tool targets the model, wherever it is).
local function near(l, p)
    return l and math.abs(l.X - p.x) < 1 and math.abs(l.Y - p.y) < 1 and math.abs(l.Z - p.z) < 1
end

-- Puts the model at p turned to yaw, unless it is there already. The model's pivot is its bottom.
function G.placeModel(model, p, yaw)
    if not valid(model) then return end
    local l = call(function() return model:K2_GetComponentLocation() end)
    local r = call(function() return model:K2_GetComponentRotation() end)
    if near(l, p) and r and math.abs(((r.Yaw - yaw + 180) % 360) - 180) < 0.5 then return end
    model:K2_SetWorldLocationAndRotation({ X = p.x, Y = p.y, Z = p.z }, { Pitch = 0, Yaw = yaw, Roll = 0 }, false, {}, true)
end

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
function G.forgetGrids() kinds, grids = {}, {} end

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

-- The yaw (degrees) of a piece's instance transform, from its rotation quaternion, or nil.
local function instanceYaw(t)
    local q = t.Rotation
    local x, y, z, w = call(function() return q.X end), call(function() return q.Y end), call(function() return q.Z end),
        call(function() return q.W end)
    if type(x) ~= 'number' or type(y) ~= 'number' or type(z) ~= 'number' or type(w) ~= 'number' then return nil end
    return math.deg(math.atan(2 * (w * z + x * y), 1 - 2 * (y * y + z * z)))
end

-- The building grid at p: { x, y, yaw } (x, y: a tile's middle) and whether a building is under p. Found from the
-- building piece under p (a line trace down from 50 cm over p, through anything that is not a building: `ignore`,
-- and up to 8 more): that piece if it is tile-sized, else a tile-sized piece of its building, else of another building
-- of its yaw nearby, else its building's origin. ctx: an object of the world (the trace's context). With no building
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
                if at then return { x = at.x, y = at.y, yaw = yaw, tri = tri }, true end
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

-- The building pieces around cell (ci, cj) of a grid frame (the platform's building; within reach cells of it), for
-- floors.fit, by grid key: above, a tile-sized piece in the middle of a cell ABOVE_FROM to ABOVE_TO over p (the floors
-- above: floors, stairs); at p's level (LEVEL_FROM to LEVEL_TO), sides (a wall-like piece on a cell's side: walls,
-- railings, windows, doors) and points (a pillar on a cell's corner). Told apart by their size (meshKind) and where
-- they stand: a bigger floor's pivot is on a tile corner, like a pillar's. From every building within range of p:
-- a base is several (15 around the user's 2x2 shaft, all on one grid, 2026-12-02); pieces off frame's grid are left
-- out. Measured there: pillars, walls and windows on its outline, floors 766 cm up around it and none over it.
local ABOVE_FROM, ABOVE_TO, LEVEL_FROM, LEVEL_TO, ON_GRID = 100, 1600, -60, 200, 0.02
G.ABOVE_FROM, G.ABOVE_TO = ABOVE_FROM, ABOVE_TO

-- The raw read behind shaftPieces: the tile-sized floor pieces, walls and pillars ({ kind = 'tile', 'wall' or 'pillar', x, y,
-- z }) of every building within range of p that stand within radius cm of p sideways and LEVEL_FROM to ABOVE_TO over it
-- (zMargin, default 0, widens that both ways). It knows no grid and no cell: shaftPick does that, from any height within
-- zMargin and any place within the radius, so one read serves a build preview's many spots (main.lua).
function G.shaftInstances(p, radius, range, zMargin)
    zMargin = zMargin or 0
    local list = {}
    for _, b in ipairs(FindAllOf('BP_DuneBuildingBase_C') or {}) do
        local l = valid(b) and call(function() return b:K2_GetActorLocation() end)
        if l and (l.X - p.x) ^ 2 + (l.Y - p.y) ^ 2 <= range * range then
            for _, comp in ipairs(components(b, '/Script/DuneSandbox.DuneInstancedBuildingComponent')) do
                local mesh = call(function() return comp.StaticMesh end)
                local kind = valid(mesh) and meshKind(mesh)
                if kind == 'tile' or kind == 'wall' or kind == 'pillar' then
                    for i = 0, (call(function() return comp:GetInstanceCount() end) or 0) - 1 do
                        local t = {}
                        if call(function() return comp:GetInstanceTransform(i, t, true) end) and t.Translation then
                            local w = t.Translation
                            local dz = w.Z - p.z
                            if dz >= LEVEL_FROM - zMargin and dz <= ABOVE_TO + zMargin and (w.X - p.x) ^ 2 + (w.Y - p.y) ^ 2 <= radius * radius then
                                list[#list + 1] = { kind = kind, x = w.X, y = w.Y, z = w.Z }
                            end
                        end
                    end
                end
            end
        end
    end
    return list
end

-- The sideways radius from p that holds every piece shaftPieces looks at for cell (ci, cj) and reach cells: the cell
-- window is reach cells either way of the cell, and p stands in the cell.
function G.shaftRadius(reach)
    return (reach * G.STEP + G.STEP / 2) * math.sqrt(2)
end

-- Pure: what shaftPieces answers, from a list of G.shaftInstances read at or around p.
function G.shaftPick(list, frame, p, ci, cj, reach)
    local pieces = { above = {}, sides = {}, points = {} }
    local r = math.rad(frame.yaw)
    local c, s = math.cos(r), math.sin(r)
    local function k(i, j) return i .. ',' .. j end
    for _, e in ipairs(list) do
        local dx, dy = e.x - frame.x, e.y - frame.y
        local u, v = (dx * c + dy * s) / G.STEP, (-dx * s + dy * c) / G.STEP
        local dz = e.z - p.z
        if math.abs(u - ci) <= reach and math.abs(v - cj) <= reach then
            local fu, fv = u - math.floor(u + 0.5), v - math.floor(v + 0.5)
            local midU, midV = math.abs(fu) < ON_GRID, math.abs(fv) < ON_GRID
            local edgeU, edgeV = math.abs(math.abs(fu) - 0.5) < ON_GRID, math.abs(math.abs(fv) - 0.5) < ON_GRID
            local cu, cv = math.floor(u + 0.5), math.floor(v + 0.5) -- the cell, when in a middle
            local lu, lv = math.floor(u), math.floor(v)             -- the lower cell, when on an edge
            if e.kind == 'tile' and midU and midV then
                if dz > ABOVE_FROM and dz <= ABOVE_TO then pieces.above[k(cu, cv)] = true end
            elseif dz >= LEVEL_FROM and dz <= LEVEL_TO then
                if e.kind == 'wall' and edgeU and midV then pieces.sides['x' .. k(lu, cv)] = true
                elseif e.kind == 'wall' and midU and edgeV then pieces.sides['y' .. k(cu, lv)] = true
                elseif e.kind == 'pillar' and edgeU and edgeV then pieces.points[k(lu, lv)] = true end
            end
        end
    end
    return pieces
end

function G.shaftPieces(frame, p, ci, cj, reach, range)
    return G.shaftPick(G.shaftInstances(p, G.shaftRadius(reach), range), frame, p, ci, cj, reach)
end

-- The floors above p, for a car of triangles (floors.triOpen): the footprints of every tile-sized and triangle piece
-- ABOVE_FROM to ABOVE_TO over p, within `reach` cm sideways of it, each { x, y, yaw, tri } (tri: a triangle, else a
-- tile), with the piece's own yaw: in a base of squares and triangles each stands at its own angle, and its height z. zMargin
-- (default 0) widens the band both ways, for a caller that reads once and uses the list from other heights (main.lua's
-- build preview): it filters by z itself, with G.ABOVE_FROM and G.ABOVE_TO.
function G.floorsAbove(p, reach, range, zMargin)
    zMargin = zMargin or 0
    local list = {}
    for _, b in ipairs(FindAllOf('BP_DuneBuildingBase_C') or {}) do
        local l = valid(b) and call(function() return b:K2_GetActorLocation() end)
        if l and (l.X - p.x) ^ 2 + (l.Y - p.y) ^ 2 <= range * range then
            local byaw = call(function() return b:K2_GetActorRotation().Yaw end) or 0
            for _, comp in ipairs(components(b, '/Script/DuneSandbox.DuneInstancedBuildingComponent')) do
                local mesh = call(function() return comp.StaticMesh end)
                local kind = valid(mesh) and meshKind(mesh)
                if kind == 'tile' or kind == 'wedge' then
                    for i = 0, (call(function() return comp:GetInstanceCount() end) or 0) - 1 do
                        local t = {}
                        if call(function() return comp:GetInstanceTransform(i, t, true) end) and t.Translation then
                            local w = t.Translation
                            local dz = w.Z - p.z
                            if dz > ABOVE_FROM - zMargin and dz <= ABOVE_TO + zMargin and (w.X - p.x) ^ 2 + (w.Y - p.y) ^ 2 <= reach * reach then
                                list[#list + 1] = { x = w.X, y = w.Y, z = w.Z, yaw = instanceYaw(t) or byaw, tri = kind == 'wedge' }
                            end
                        end
                    end
                end
            end
        end
    end
    return list
end

-- ---- car parts: StaticMeshActors we spawn, Movable, BlockAll collision. They are never saved and vanish with the
-- world. Unused parts are hidden and reused rather than destroyed: a destroyed actor leaves the world at once but its
-- UObject stays "valid" (IsValid, FindAllOf) until the next garbage collection, which a later lookup could trip on.
-- Returns the new part's path, or nil when it could not be made (the caller tries again later).
function G.spawnPart(pawn, meshPath, p, yaw)
    local mesh = asset(meshPath)
    local world = call(function() return pawn:GetWorld() end)
    if not mesh or not valid(world) then return nil end
    local a = call(function()
        return world:SpawnActor(StaticFindObject('/Script/Engine.StaticMeshActor'),
            { X = p.x, Y = p.y, Z = p.z }, { Pitch = 0, Yaw = yaw, Roll = 0 })
    end)
    if not valid(a) then return nil end
    local c = call(function() return a.StaticMeshComponent end)
    if not valid(c) then return nil end
    c:SetMobility(2) -- Movable
    c:SetStaticMesh(mesh)
    return G.pathOf(a)
end

-- Shows the mesh at meshPath on a part. False when the part or the mesh is missing (the part keeps its mesh).
function G.setPartMesh(path, meshPath)
    local a = G.find(path)
    local c = a and call(function() return a.StaticMeshComponent end)
    local mesh = valid(c) and asset(meshPath) or nil
    if not mesh then return false end
    c:SetStaticMesh(mesh) -- the engine ignores the same mesh again
    return true
end

-- Car tiles left in this world by an earlier run of the mod or a test: Movable StaticMeshActors showing one of the
-- car tile meshes (names: a set of mesh names). Hidden and returned as paths.
function G.leftovers(names)
    local tiles = {}
    for _, a in ipairs(FindAllOf('StaticMeshActor') or {}) do
        local c = valid(a) and not destroyed(a) and call(function() return a.StaticMeshComponent end) or nil
        if valid(c) and call(function() return c.Mobility end) == 2 then
            local m = call(function() return c.StaticMesh end)
            if valid(m) and names[call(function() return m:GetFName():ToString() end) or ''] then
                c:SetVisibility(false, true)
                a:SetActorEnableCollision(false)
                tiles[#tiles + 1] = G.pathOf(a)
            end
        end
    end
    return tiles
end

function G.placePart(path, p, yaw)
    local a = G.find(path)
    if a then a:K2_SetActorLocationAndRotation({ X = p.x, Y = p.y, Z = p.z }, { Pitch = 0, Yaw = yaw, Roll = 0 }, false, {}, true) end
end

function G.showPart(path, on)
    local a = G.find(path)
    if a == nil then return end
    local c = call(function() return a.StaticMeshComponent end)
    if valid(c) then c:SetVisibility(on, true) end
    a:SetActorEnableCollision(on)
end

-- A 2x2 car's other tiles ride on its first tile (keeping their world place).
function G.attachTile(child, parent)
    local c, p = G.find(child), G.find(parent)
    if c and p then c:K2_AttachToActor(p, NAME_None, 1, 1, 1, false) end
end

function G.detachTile(child)
    local c = G.find(child)
    if c then c:K2_DetachFromActor(1, 1, 1) end
end

-- ---- vehicles riding a car ---------------------------------------------------------------------------------------
-- Vehicles (sandbikes, buggies, ornithopters...) run on the game's own vehicle physics (Funcom's, 20 steps a second,
-- gravity 1500 cm/s2), which takes a car's tiles for still ground. Left to it, a vehicle on a moving car went wrong
-- (measured in game, 2026-12-02): 10 s after it stops a vehicle sleeps, and a sleeping one stays where it is, hanging in
-- the air once the car has gone; and a car going down faster than the vehicle falls (a short ride at 500 cm/s starts
-- at 2.3 g) leaves it behind, to land hard and bounce. So while a car moves, every vehicle on it is moved with it,
-- every frame, by TeleportTo, which moves the vehicle's physics body too: setting the actor's location does not (the
-- physics puts it back). The vehicle keeps its state (asleep or awake, at rest on the car): the full Garage-Rooftop
-- rides at 500 cm/s kept it within 0.01 cm of the car, asleep, awake and with the player in it.

-- Every vehicle in the world but class defaults and one hanging from a Carrier Ornithopter: { path, x, y, z } each.
function G.vehicles()
    local list = {}
    for _, v in ipairs(FindAllOf('DuneVehicle') or {}) do
        if valid(v) and v:GetFName():ToString():sub(1, 9) ~= 'Default__' and not destroyed(v)
            and call(function() return v.bHidden end) ~= true
            and not valid(call(function() return v:GetAttachParentActor() end)) then
            local l = call(function() return v:K2_GetActorLocation() end)
            if l then list[#list + 1] = { path = G.pathOf(v), x = l.X, y = l.Y, z = l.Z } end
        end
    end
    return list
end

-- Moves a vehicle up or down by dz, physics and all. TeleportTo refuses a vehicle someone sits in (the seated character
-- is in its way), so the seated characters' collision is off for the call. True when it moved, false when TeleportTo
-- refused (something else in the way), nil when the vehicle is gone.
function G.carryVehicle(path, dz)
    local v = G.find(path)
    if not v then return nil end
    local seated = {}
    for _, c in ipairs(call(function() return v:GetSeatedCharacters() end) or {}) do
        if not valid(c) then c = call(function() return c:get() end) end -- array elements may come wrapped
        if valid(c) and call(function() return c:GetActorEnableCollision() end) == true then seated[#seated + 1] = c end
    end
    for _, c in ipairs(seated) do call(function() c:SetActorEnableCollision(false) end) end
    local moved = call(function()
        local l = v:K2_GetActorLocation()
        local r = v:K2_GetActorRotation()
        return v:K2_TeleportTo({ X = l.X, Y = l.Y, Z = l.Z + dz }, { Pitch = r.Pitch, Yaw = r.Yaw, Roll = r.Roll })
    end)
    for _, c in ipairs(seated) do call(function() c:SetActorEnableCollision(true) end) end
    return moved == true
end

-- The pentashields (and Prudence doors: the same kind) whose collision box crosses a car's column: c = { x, y, yaw,
-- hx, hy } (its middle, its grid's yaw, half its size along the grid's axes), any height. Paths. A shield's box blocks
-- vehicles and pawns; the game lets those with access through by its own means, which TeleportTo knows nothing of: it
-- refused to move a vehicle into a shield across the shaft, and the car left the vehicle behind under it (the user's
-- ornithopter elevators, 2026-12-02: a pentashield hatch over each shaft). Measured: a box put on a shield's
-- ignore-when-moving list teleports into it (refused without).
function G.shieldsAcross(c)
    local list = {}
    local reach = math.sqrt(c.hx * c.hx + c.hy * c.hy)
    for _, s in ipairs(FindAllOf('PentashieldBase') or {}) do
        local box = valid(s) and not destroyed(s) and call(function() return s.m_DoorCollisionBoxComponent end)
        if box and valid(box) then
            local near = call(function()
                local l, r = box:K2_GetComponentLocation(), box:K2_GetComponentRotation()
                local e, sc = box.BoxExtent, box:K2_GetComponentScale()
                local dx, dy = c.x - l.X, c.y - l.Y
                local a = math.rad(r.Yaw)
                local lx, ly = dx * math.cos(a) + dy * math.sin(a), -dx * math.sin(a) + dy * math.cos(a)
                local ox, oy = math.max(0, math.abs(lx) - e.X * sc.X), math.max(0, math.abs(ly) - e.Y * sc.Y)
                return ox * ox + oy * oy <= reach * reach
            end)
            if near then list[#list + 1] = G.pathOf(s) end
        end
    end
    return list
end

-- A vehicle's moves ignore these actors (paths), or stop ignoring them (on = false): on each of its colliding parts,
-- which TeleportTo tests one by one (vehicles have no movement component: root and every colliding child, 19 to 31
-- parts measured). Set for a ride, cleared after it.
function G.vehicleIgnores(path, actorPaths, on)
    local v = G.find(path)
    if not v or #actorPaths == 0 then return end
    local actors = {}
    for _, p in ipairs(actorPaths) do actors[#actors + 1] = G.find(p) end
    if #actors == 0 then return end
    for _, c in ipairs(components(v, '/Script/Engine.PrimitiveComponent')) do
        if (call(function() return c:GetCollisionEnabled() end) or 0) ~= 0 then
            for _, a in ipairs(actors) do call(function() c:IgnoreActorWhenMoving(a, on) end) end
        end
    end
end

-- The player's character when on foot, from the player controller's path: { pawn (this frame only), x, y, feet (its
-- capsule's bottom), half (the capsule's half height) }. Nil in a vehicle: the controller's pawn is the vehicle then,
-- which has no capsule (the property reads as an invalid placeholder).
function G.walker(pcPath)
    local pc = G.find(pcPath)
    local pawn = pc and call(function() return pc:K2_GetPawn() end)
    local cap = valid(pawn) and call(function() return pawn.CapsuleComponent end)
    if not valid(cap) then return nil end
    local half = call(function() return cap:GetScaledCapsuleHalfHeight() end)
    local l = call(function() return pawn:K2_GetActorLocation() end)
    if not (half and l) then return nil end
    return { pawn = pawn, x = l.X, y = l.Y, feet = l.Z - half, half = half }
end

-- Puts a walker (G.walker) with its feet at height z, where it stands, facing as it was. False when the spot is blocked.
function G.stand(w, z)
    return call(function()
        local r = w.pawn:K2_GetActorRotation()
        return w.pawn:K2_TeleportTo({ X = w.x, Y = w.y, Z = z + w.half }, { Pitch = r.Pitch, Yaw = r.Yaw, Roll = r.Roll })
    end) == true
end

-- ---- the hotbar's number keys ------------------------------------------------------------------------------------
-- Keys 1-8 are the game's RadialShortcuts input context (IMC_RadialShortcuts: shortcut slots 1-8). The game's own
-- RadialShortcutsBlacklist context switches it off: added, the shortcut mapping leaves Enhanced Input on the next
-- frame; removed, it comes back (tested in game, 2026-11-27). Returns true when this call switched them off (false
-- when the game had already done it, so it is left to the game, or when it failed).
local MUTE = 'RadialShortcutsBlacklist'
-- True when the hotbar's input context is on, false when it is off, nil when that cannot be asked.
function G.shortcutsMuted()
    local utils = G.find('/Script/DuneSandbox.Default__InputSystemUtils')
    local pc = utils and FindFirstOf('PlayerController')
    if not valid(pc) then return nil end
    local has = call(function() return utils:HasInputContext(pc, { Name = FName(MUTE) }) end)
    if type(has) == 'boolean' then return has end
    return nil
end

function G.muteShortcuts(on)
    local utils = G.find('/Script/DuneSandbox.Default__InputSystemUtils')
    local pc = utils and FindFirstOf('PlayerController')
    if not valid(pc) then return false end
    local context = { Name = FName(MUTE) }
    if not on then
        call(function() utils:RemoveInputContext(pc, context, {}) end)
        return false
    end
    if call(function() return utils:HasInputContext(pc, context) end) ~= false then return false end
    return call(function() utils:AddInputContext(pc, context, {}) return true end) == true
end

-- The actor the crosshair is on: a line trace from the camera along the view, up to `reach` cm, the player's own pawn ignored (the same
-- trace the build preview uses). Returns its address and its full name, or nil (nothing hit, or the camera cannot be read). The game
-- stops polling the prompt of a console after the player is teleported until they look away and back; main.lua uses this to know the
-- player still looks at it (the hotbar lock) when the game's own polls are gone.
function G.aimedAt(reach)
    local pc, pawn = G.player()
    local kismet = pc and StaticFindObject(KISMET)
    if not valid(kismet) then return nil end
    local cam = call(function() return pc.PlayerCameraManager end)
    if not valid(cam) then return nil end
    local from, turn = call(function() return cam:GetCameraLocation() end), call(function() return cam:GetCameraRotation() end)
    local x, y, z = call(function() return from.X end), call(function() return from.Y end), call(function() return from.Z end)
    local pitch, yaw = call(function() return turn.Pitch end), call(function() return turn.Yaw end)
    if type(x) ~= 'number' or type(y) ~= 'number' or type(z) ~= 'number' or type(pitch) ~= 'number' or type(yaw) ~= 'number' then return nil end
    local p, w = math.rad(pitch), math.rad(yaw)
    local to = { X = x + math.cos(p) * math.cos(w) * reach, Y = y + math.cos(p) * math.sin(w) * reach, Z = z + math.sin(p) * reach }
    local hit = {}
    local struck = call(function()
        return kismet:LineTraceSingle(pawn, { X = x, Y = y, Z = z }, to, 0, false, {}, 0, hit, true, NO_COLOUR, NO_COLOUR, 0)
    end)
    local actor = struck == true and call(function() return hit.HitObjectHandle.Actor:Get() end)
    if not valid(actor) then return nil end
    return call(function() return actor:GetAddress() end), call(function() return actor:GetFullName() end)
end

-- How long a game sound event plays, in seconds (the game's answer: its longest variant), or nil.
function G.soundLength(eventPath)
    local statics = G.find('/Script/DuneSandbox.Default__DuneAudioStatics')
    local event = statics and asset(eventPath)
    if not event then return nil end
    return call(function() return statics:GetEventDuration(event) end)
end

-- Plays a game sound event (Funcom's FcAudio) at a part, following it. False when the game could not take it.
function G.playSound(eventPath, path)
    local statics = G.find('/Script/DuneSandbox.Default__DuneAudioStatics')
    local a = statics and G.find(path)
    local where = a and call(function() return a.RootComponent end)
    local event = valid(where) and asset(eventPath) or nil
    if not event then return false end
    return call(function() statics:PlayAudioEvent(a, event, where) return true end) == true
end

-- ---- teleport (where there is no car) ----------------------------------------------------------------------------
function G.fade(pc, from, to, seconds, hold)
    local cam = call(function() return pc.PlayerCameraManager end)
    if not valid(cam) then return nil end
    return call(function()
        cam:StartCameraFade(from, to, seconds, { R = 0, G = 0, B = 0, A = 1 }, false, hold)
        return true
    end)
end

-- Moves the pawn to p, turning it and the view by `turn` degrees. TeleportTo refuses a blocked spot after looking for
-- room nearby, so spots around the destination console are tried after the exact one.
function G.teleport(p, turn, console)
    local pc, pawn = G.player()
    if not pc then return false, 'no player' end
    local r = pawn:K2_GetActorRotation()
    local rot = { Pitch = r.Pitch, Yaw = r.Yaw + turn, Roll = r.Roll }
    local spots = { p }
    for i = 0, 7 do
        local a = math.rad(i * 45)
        spots[#spots + 1] = { x = console.x + 120 * math.cos(a), y = console.y + 120 * math.sin(a), z = p.z }
    end
    for i, s in ipairs(spots) do
        if pawn:K2_TeleportTo({ X = s.x, Y = s.y, Z = s.z }, rot) then
            if turn ~= 0 then
                local cr = pc:GetControlRotation()
                pc:SetControlRotation({ Pitch = cr.Pitch, Yaw = cr.Yaw + turn, Roll = cr.Roll })
            end
            return true, i == 1 and 'exact spot' or ('spot ' .. i - 1 .. ' around the console')
        end
    end
    return false, 'every spot is blocked'
end

-- ---- doors and hatches (Elevator/research/DOORS_DESIGN.md) ---------------------------------------------------------------
-- A hand's Open or Close on a door is a NEW OpenDoorInteraction / CloseDoorInteraction object (outer: the player's character) with
-- m_Instigator set to the character and m_Target (an interface, 16 bytes at 0x128) pointing at the door's InteractableBaseComponent:
-- its address and the interface inside it, at +880. Then OnStartInteraction() and OnCompleteInteraction(), as Portals' seat.lua does
-- for a vehicle seat (found live 2026-12-13: wide doors and hatches obeyed from 2.5 to 10.4 m; the call is idempotent, a close is refused
-- with something in the doorway). The target is written natively (WiseCore's helper), and only when the layout is the measured one.
-- A door's own "close automatically" setting is a player action, PlaceableActionUpdateShouldDoorClose, sent as the game's own UI does.
-- A door's real pose is read from its mesh bones: GetState() says 0 for every door, whatever it does.
local ROOT = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/Scripts/[^/]+$')
-- The native helper's Lua side comes from WiseCore (Scripts/shared/native.lua, found by NativeSharedFolder). Without it (an older WiseCore, or
-- no restart after updating it) the doors stay as the game has them: `available` answers false and doorCheck says why.
local loaded, native = pcall(function() return dofile(NativeSharedFolder() .. '/native.lua') end)
local nativeWhy
if not loaded then
    nativeWhy = tostring(native)
    native = { available = function() return false end }
end
G.native = native -- (tests replace its functions)
G.nativeWhy = nativeWhy
local SCRIPT = '/Script/DuneSandbox.'
local TARGET_OFFSET, INTERFACE_OFFSET, IMAGE_WINDOW = 0x128, 880, 0x40000000
local DOOR_COMPONENT = 'InteractableBaseComponent'

-- The doors and hatches (PlaceableDoorBase) within `tol` cm of height z: { path, x, y, z, class, hatch } each. The hidden copies
-- the build menu keeps at 0, 0, -5000 are never near a floor.
function G.doors(z, tol)
    local list = {}
    for _, d in ipairs(FindAllOf('PlaceableDoorBase') or {}) do
        if valid(d) and d:GetFName():ToString():sub(1, 9) ~= 'Default__' and not destroyed(d)
            and call(function() return d.m_bIsHologram end) ~= true and call(function() return d.bHidden end) ~= true then
            local l = call(function() return d:K2_GetActorLocation() end)
            if l and math.abs(l.Z - z) <= tol then
                local class = call(function() return d:GetClass():GetFName():ToString() end) or ''
                list[#list + 1] = { path = G.pathOf(d), x = l.X, y = l.Y, z = l.Z, class = class, hatch = class:find('Hatch', 1, true) ~= nil }
            end
        end
    end
    return list
end

-- The path of the door standing at x, y, z (as doors.txt keeps it, to the cm), or nil.
function G.doorAt(x, y, z)
    for _, d in ipairs(G.doors(z, 50)) do
        if math.abs(d.x - x) <= 50 and math.abs(d.y - y) <= 50 then return d.path end
    end
    return nil
end

-- The player's character: the controller's Character, which is empty while the controller drives a vehicle; then the character seated
-- in the vehicle it controls (a vehicle's GetSeatedCharacters, as carryVehicle reads it; one the controller's own: FindFirstOf would
-- find any character of the world). Whether the game takes a press from a seated character is not known: the press is tried, and
-- doors.lua logs the outcome.
local function character()
    local pc = FindFirstOf('PlayerController')
    local c = valid(pc) and call(function() return pc.Character end)
    if valid(c) then return c end
    local pawn = valid(pc) and call(function() return pc:K2_GetPawn() end)
    if not valid(pawn) then return nil end
    local seated = {}
    for _, s in ipairs(call(function() return pawn:GetSeatedCharacters() end) or {}) do
        if not valid(s) then s = call(function() return s:get() end) end
        if valid(s) then seated[#seated + 1] = s end
    end
    for _, s in ipairs(seated) do -- the one this controller owns (if the game still says so while it sits)
        local owner = call(function() return s:GetController() end)
        if valid(owner) and owner:GetAddress() == pc:GetAddress() then return s end
    end
    if #seated == 1 then return seated[1] end -- alone in it: it is the player's
    return nil
end

-- Is m_Target where it was measured in this interaction class? Read from the game's own reflection, once per class.
local layoutOk = {}
local function interactionClass(kind)
    local cls = call(function() return StaticFindObject(SCRIPT .. kind .. 'DoorInteraction') end)
    if not valid(cls) then return nil, 'the game has no ' .. kind .. 'DoorInteraction' end
    if layoutOk[kind] == nil then
        local found
        local super = call(function() return cls:GetSuperStruct() end)
        if valid(super) then
            pcall(function() super:ForEachProperty(function(p) if p:GetFName():ToString() == 'm_Target' then found = p:GetOffset_Internal() end end) end)
        end
        layoutOk[kind] = found == TARGET_OFFSET
    end
    if not layoutOk[kind] then return nil, kind .. 'DoorInteraction has another layout than measured (a game update?)' end
    return cls
end

-- The address of the door's interaction component, when it is the measured one: exactly an InteractableBaseComponent whose interface
-- vtable (at +880) is in the same image as its own. nil, why otherwise.
local function componentAddress(door)
    local comp = call(function() return door.m_InteractionsComponent end)
    if not valid(comp) then return nil, 'the door has no interaction component' end
    if call(function() return comp:GetClass():GetFName():ToString() end) ~= DOOR_COMPONENT then return nil, 'its interaction component is not the one measured' end
    local at = comp:GetAddress()
    local own, face = native.read(at, 8), native.read(at + INTERFACE_OFFSET, 8)
    if not (own and face) then return nil, 'its interaction component cannot be read' end
    local a, b = native.u64(own, 0), native.u64(face, 0)
    if a < 0x10000 or b < 0x10000 or math.abs(a - b) > IMAGE_WINDOW then return nil, 'its interaction component has another layout than measured (a game update?)' end
    return at
end

-- Can this door be worked? true; nil when it is gone; false and why when not (third result true: for every door, the helper is missing).
-- Nothing is changed.
function G.doorCheck(path)
    local door = G.find(path)
    if not door then return nil end
    if not native.available() then
        return false, G.nativeWhy and ('the native helper of WiseCore is missing: ' .. G.nativeWhy)
            or 'the native helper of WiseCore is missing (an old WiseCore, or the game was not restarted after updating it)', true
    end
    local at, why = componentAddress(door)
    if not at then return false, why end
    for _, kind in ipairs({ 'Open', 'Close' }) do
        local cls, why2 = interactionClass(kind)
        if not cls then return false, why2 end
    end
    return true
end

-- A hand's Open or Close (kind) on the door. true when the game took it, false (and why) when the game refused it (something in the way), nil
-- when the door is gone, 'later' (and why) when it could not be asked at all (no character, an object that would not build...): not a refusal.
-- A press on a door already in that state does nothing, and the game returns true.
function G.doorPress(path, kind)
    local door = G.find(path)
    if not door then return nil end
    local at, why = componentAddress(door)
    if not at then return 'later', why end
    local who = character()
    if not who then return 'later', 'the player\'s character is not there' end
    local cls, why2 = interactionClass(kind)
    if not cls then return 'later', why2 end
    local inst = call(function() return StaticConstructObject(cls, who) end)
    if not valid(inst) then return 'later', 'the interaction could not be built' end
    if not pcall(function() inst.m_Instigator = who end) then return 'later', 'the interaction\'s instigator could not be set' end
    if not native.write(inst:GetAddress() + TARGET_OFFSET, native.pack(at, 8) .. native.pack(at + INTERFACE_OFFSET, 8)) then return 'later', 'the interaction\'s target could not be written' end
    local instigator = call(function() return inst:GetInstigator() end)
    local target = call(function() return inst:GetTargetActor() end)
    if not (valid(instigator) and instigator:GetAddress() == who:GetAddress()) then return 'later', 'the interaction does not have the character as instigator' end
    if not (valid(target) and target:GetAddress() == door:GetAddress()) then return 'later', 'the interaction does not resolve to the door' end
    if not pcall(function() inst:OnStartInteraction() end) then return 'later', 'the game refused to start the interaction' end
    local done = call(function() return inst:OnCompleteInteraction() end)
    if done == false then return false, 'the game refused it (something in the doorway?)' end
    return true
end

-- The game takes a door's "close automatically" setting only when the player's character is within about 10 m of the door, checked at
-- the moment of the call (measured 2026-12-13 on 40 doors of 32 kinds: 10.0 m took it, 10.2 m did not; the call returns true either
-- way; opening and closing are not limited). So from farther, `send` runs with the character moved next to the door and put straight
-- back, inside this one call: no frame is drawn in between, and the game accepted it with the character 45.8 m away (afterwards the
-- same spot, the same facing, walking). A character not on foot (a driver: the pawn is the vehicle) is not moved.
-- NEVER while the character stands on something that moves: a rider of a descending car hovers a few cm over its floor, the game checks
-- for a floor at the spot the character is put back to, finds none and leaves it falling (the user's report 2026-12-13). The caller
-- decides (`allowed` false: sent from where the character is).
-- Returns what `send` returns, then true when the character was moved, then a note when its movement mode changed (walking to anything
-- else). Raises an error when the character could not be put back (it never stays unreported next to a door).
local SETTING_REACH = 900 -- cm: from nearer than this the character stays where it is
local HOP_SPOTS = { { 300, 0 }, { -300, 0 }, { 0, 300 }, { 0, -300 }, { 600, 0 }, { -600, 0 }, { 0, 600 }, { 0, -600 }, { 0, 0 } } -- cm from the door, the first free one
function G.hop(pc, door, send, allowed)
    if allowed == false then return send() end
    local pawn = valid(pc) and call(function() return pc:K2_GetPawn() end)
    local cap = valid(pawn) and call(function() return pawn.CapsuleComponent end)
    local here = valid(cap) and call(function() return pawn:K2_GetActorLocation() end)
    local at = call(function() return door:K2_GetActorLocation() end)
    local rot = here and call(function() return pawn:K2_GetActorRotation() end)
    local half = rot and call(function() return cap:GetScaledCapsuleHalfHeight() end)
    if not (at and half) then return send() end
    local back = { X = here.X, Y = here.Y, Z = here.Z } -- plain copies, taken before the character moves
    local facing = { Pitch = rot.Pitch, Yaw = rot.Yaw, Roll = rot.Roll }
    if math.sqrt((here.X - at.X) ^ 2 + (here.Y - at.Y) ^ 2 + (here.Z - at.Z) ^ 2) <= SETTING_REACH then return send() end
    local modeBefore = call(function() return pawn.CharacterMovement.MovementMode end)
    local moved = false
    for _, o in ipairs(HOP_SPOTS) do
        if call(function() return pawn:K2_TeleportTo({ X = at.X + o[1], Y = at.Y + o[2], Z = at.Z + half }, facing) end) == true then
            moved = true
            break
        end
    end
    if not moved then return send() end -- nothing free next to the door: sent from here (the game may ignore it)
    local ok, sent = pcall(send)
    -- Back to the exact spot: K2_SetActorLocation as a teleport, no sweep, puts it where it was (K2_TeleportTo may nudge a character that
    -- touches the floor out of overlap, a few cm up). Checked by reading the location; K2_TeleportTo is the fallback.
    local function atHome()
        local l = call(function() return pawn:K2_GetActorLocation() end)
        return l ~= nil and math.abs(l.X - back.X) < 1 and math.abs(l.Y - back.Y) < 1 and math.abs(l.Z - back.Z) < 1
    end
    call(function() return pawn:K2_SetActorLocation(back, false, {}, true) end)
    local home = atHome()
    for _ = 1, 5 do
        if home then break end
        call(function() return pawn:K2_TeleportTo(back, facing) end)
        home = atHome()
    end
    if not home then error('the player\'s character could not be put back after sending a door setting') end
    if not ok then error(sent) end
    local mode1 = call(function() return pawn.CharacterMovement.MovementMode end)
    local note = nil
    if modeBefore ~= nil and mode1 ~= nil and modeBefore ~= mode1 then note = string.format('its movement mode went from %s to %s', tostring(modeBefore), tostring(mode1)) end
    -- The put-back is exact when read at once, but a fall or a floor re-found starts on a later frame: look again 120 and 400 ms after and
    -- report (G.onHopDrift, one line each) when the character is more than 1 cm higher or lower than before or its movement mode differs.
    for _, ms in ipairs({ 120, 400 }) do
        ExecuteInGameThreadWithDelay(ms, function()
            if not valid(pawn) then return end
            local l = call(function() return pawn:K2_GetActorLocation() end)
            local m = call(function() return pawn.CharacterMovement.MovementMode end)
            if not (l and G.onHopDrift) then return end
            local dz = l.Z - back.Z
            if math.abs(dz) > 1 or (modeBefore ~= nil and m ~= nil and m ~= modeBefore) then
                G.onHopDrift(string.format('%d ms after the put-back the character is %.1f cm %s than before, movement mode %s (before: %s)',
                    ms, math.abs(dz), dz >= 0 and 'higher' or 'lower', tostring(m), tostring(modeBefore)))
            end
        end)
    end
    return sent, true, note
end

-- The door's "close automatically" setting, as the player's own settings menu sends it. true when sent, false when not, nil when the door
-- is gone; then true when the character was moved next to the door for the call, then a note (G.hop). `hop` false: never moved.
-- (A struct parameter: a bad call here could crash the game, so every object is checked first.)
function G.doorAutoClose(path, value, hop)
    local door = G.find(path)
    if not door then return nil end
    local handler, pc = FindFirstOf('PlayerActionSystemHandler'), FindFirstOf('PlayerController')
    local cls = call(function() return StaticFindObject(SCRIPT .. 'PlaceableActionUpdateShouldDoorClose') end)
    if not (valid(handler) and valid(pc) and valid(cls)) then return false end
    local function send()
        local act = call(function() return StaticConstructObject(cls, handler) end)
        if not valid(act) then return false end
        if not pcall(function()
            act.m_Instigator = pc
            act.m_Placeable = door
            act.m_bShouldDoorCloseAutomatically = value
        end) then return false end
        return pcall(function() handler:ServerPerformAction({ m_ActionMessage = act }) end)
    end
    return G.hop(pc, door, send, hop)
end

-- A door's state as the game keeps and saves it (found 2026-12-13, Elevator/research/DOORS_DESIGN.md): PlaceableDoorBase.m_Replicator
-- (FglCore's Replicator, nothing of it is reflected) holds at +96 a TArray<uint8> { data, Num, Max } whose 4 bytes are the DoorComponent
-- struct: [1] m_DoorState (EDoorState: 0 Opened, 1 ClosedByPlayer, 2 ClosedAutomatically), [2] the "close automatically" setting, and
-- two more settings. Every placeable door of every class read so far (wide, tall, hatch, garage, outpost, Choam, Twitch) has Num 4, Max 16.
local REPLICATOR_ARRAY = 96
local replicatorAt -- offset of m_Replicator in a PlaceableDoorBase, from reflection (false: not found)
local function replicatorOffset()
    if replicatorAt == nil then
        replicatorAt = false
        local cls = call(function() return StaticFindObject(SCRIPT .. 'PlaceableDoorBase') end)
        if valid(cls) then
            pcall(function()
                cls:ForEachProperty(function(p)
                    if p:GetFName():ToString() == 'm_Replicator' then replicatorAt = p:GetOffset_Internal() end
                end)
            end)
        end
    end
    return replicatorAt or nil
end

-- { open = true when its state is Opened, auto = its "close automatically" setting } | nil when the door is gone | false, why when the
-- bytes are not what was measured (nothing is pressed for such a door).
function G.doorState(path)
    local door = G.find(path)
    if not door then return nil end
    if not native.available() then return false, 'the native helper of WiseCore is missing' end
    local at = replicatorOffset()
    if not at then return false, 'the door has no replicator' end
    local head = native.read(door:GetAddress() + at + REPLICATOR_ARRAY, 16)
    if not head or #head < 16 then return false, 'the door\'s state cannot be read' end
    local data, num, max = string.unpack('<I8 i4 i4', head)
    if num ~= 4 or max < 4 then return false, 'the door\'s state is not laid out as measured' end
    local bytes = native.read(data, 4)
    if not bytes or #bytes < 4 then return false, 'the door\'s state cannot be read' end
    local state, auto = bytes:byte(1), bytes:byte(2)
    if state > 2 or auto > 1 then return false, 'the door\'s state has unknown values' end
    return { open = state == 0, auto = auto == 1 }
end

return G
