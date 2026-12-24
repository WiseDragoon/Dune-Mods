-- Ghosts of a build preview: meshes in the game's translucent build material, shown beside the game's own preview while it is
-- out. WiseCore carries this file (Scripts/shared/ghost.lua); the Elevator's car (its platform's preview shows the car's tiles
-- where the scan will put them) and the Storage Sorter's Vehicle Service Crane (its preview shows the arm, the claws and the
-- props) use it. StaticMeshActors we spawn, as the car's own tiles and DragBuild's area preview are: Movable, no collision (the
-- grid's line traces, the player and the game's overlap check pass through them), never saved, gone with the world.
-- Also here: finding the player's build preview (M.handler, M.placeable), the pieces the build tool carries (M.carried) and the
-- game's verdict on the spot (M.verdict), which the mods that look at the build preview all need.
--
-- A mesh must have its non-Nanite geometry: a preview draws without Nanite. A building piece's mesh always has it (the car's
-- tiles); a prop's has it only when it was loaded with the console variable on (WiseCore does that at the main menu for a
-- piece's `model` and its `previewMeshes`, MODDING-NOTES "Build previews"), else it draws nothing.
--
-- The look is the game's own build preview (measured in game, 2026-12-09: all 30 car tile meshes, squares and triangles, trims
-- and panels included, drew as clean translucent green; MODDING-NOTES "Build previews"): a dynamic copy of the brush
-- handler's material (MI_Building_Materialization_Brush) with both colours the game's "can build" green, on every slot of the
-- mesh; Nanite off before the mesh is set (a translucent material draws magenta through Nanite).
--
-- Unused ghosts are hidden and reused, not destroyed: a destroyed actor leaves the world at once but its UObject stays
-- "valid" until the next garbage collection. Hiding only turns the visibility off and keeps the mesh and its material: the
-- crosshair crossing a console's top and sides makes the preview come and go from frame to frame, and setting a mesh again
-- (it rebuilds the draw state of every slot) is far dearer than a visibility flag. release() is for when the preview is gone:
-- a ghost then keeps no mesh, because Elevator's start-up pass (game.leftovers) takes back any Movable StaticMeshActor
-- showing a car tile mesh as a car tile of its own, and would take these.
-- RULE: check valid(o) before using any object from a property or a lookup (game.lua says why).
local M = {}

local KISMET_MATERIAL = '/Script/Engine.Default__KismetMaterialLibrary'
local PLACEABLE_BRUSH = '/Script/DuneSandbox.PlaceableBrush'
local BUILDING_SETTINGS = '/Script/DuneSandbox.Default__BuildingSettings'
local MESH_ACTOR = '/Script/Engine.StaticMeshActor'
local SILENT_PART = '/Script/Landscape.ControlPointMeshComponent'
local IDENTITY = { Translation = { X = 0, Y = 0, Z = 0 }, Rotation = { X = 0, Y = 0, Z = 0, W = 1 }, Scale3D = { X = 1, Y = 1, Z = 1 } }
local SPAWNS_PER_CALL = 12 -- new ghost actors per show: a 5x9 car (45 tiles) comes in over a few frames, without a stutter (30 took 41 ms)

local function call(f) local ok, v = pcall(f) if ok then return v end end
local function valid(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end
local function pathOf(o) return call(function() return o:GetFullName():match('^%S+ (.+)$') end) end

-- Class objects and class defaults: the engine never frees them, so they are found once and kept.
local fixed = {}
local function permanent(path)
    if fixed[path] then return fixed[path] end
    local o = call(function() return StaticFindObject(path) end)
    if valid(o) then fixed[path] = o return o end
end

local function find(path)
    local o = path and call(function() return StaticFindObject(path) end)
    if valid(o) then return o end
end

-- The game's "can build" colour (BuildingSettings.m_CanBuildHologramBrushColors[1]; live: (0, 1, 0.455, 1)).
local function canBuildColor()
    local s = permanent(BUILDING_SETTINGS)
    local c
    call(function()
        s.m_CanBuildHologramBrushColors:ForEach(function(_, e)
            if not c then
                local v = e:get()
                c = { R = v.R, G = v.G, B = v.B, A = v.A }
            end
        end)
    end)
    if c and type(c.R) == 'number' then return c end
    return { R = 0, G = 1, B = 0.455, A = 1 }
end

-- The player's build brush handler (pawn.m_DuneBuildSystemComponent.m_BrushHandler), or nil. A player lookup: about 0.3 ms.
function M.handler()
    local pc = call(function() return FindFirstOf('DunePlayerController') end)
    local pawn = valid(pc) and call(function() return pc.Pawn end)
    local comp = valid(pawn) and call(function() return pawn.m_DuneBuildSystemComponent end)
    local h = valid(comp) and call(function() return comp.m_BrushHandler end)
    if valid(h) then return h end
end

-- The placeable preview the handler h has out: its brush, its hologram (the piece's own class with m_bIsHologram) and the
-- hologram's row name (WiseCore pieces share their base's class: the row tells which piece this is; nil when it cannot be
-- read). Nil for anything else: no preview, or a building piece's.
function M.placeable(h)
    local brush = call(function() return h.m_BuildableBrush end)
    if not valid(brush) then return nil end
    local placeable = permanent(PLACEABLE_BRUSH)
    if not placeable or call(function() return brush:IsA(placeable) end) ~= true then return nil end
    local hologram = call(function() return brush.m_PlaceableBlueprint end)
    if not valid(hologram) then return nil end
    return brush, hologram, call(function() return hologram.m_BuildingType.Name:ToString() end)
end

-- The addresses of the placed pieces the player's build tool is carrying right now (a piece being moved): the brush's preview (a moved
-- piece is its own preview, not a hologram: Placement Snap found it so), the piece the brush is linked to, and the one the build
-- character component says it is moving (m_PlaceableBeingMoved). A mod that scans the world's pieces leaves these alone: the game puts
-- the piece where the player aims, every frame. Empty when nothing is carried. A set { [address] = true }.
function M.carried()
    local set = {}
    local h = M.handler()
    local brush = valid(h) and call(function() return h.m_BuildableBrush end)
    local comp = valid(h) and call(function() return h.m_BuildingPlayerCharacterComponent end)
    local function add(o)
        local at = valid(o) and call(function() return o:GetAddress() end)
        if at then set[at] = true end
    end
    if valid(brush) then
        add(call(function() return brush.m_PlaceableBlueprint end))
        add(call(function() return brush.m_LinkedPlaceable end))
    end
    if valid(comp) then add(call(function() return comp.m_PlaceableBeingMoved end)) end
    return set
end

-- The game's placement verdict for the preview out now, read from the build indicator's events (Placement Snap's finding, live
-- 2026-11-28: ShowCanPlaceIndicator(CanBePlaced) is called every frame while a preview is out): true (it can be placed here), false
-- (it cannot: "Not enough support"...), or nil when there is no fresh word (no preview out, or the indicator's Blueprint is not loaded
-- yet: the hook is tried every 5 s, from the first call on). Fresh: set within the last 0.25 s.
local INDICATOR = '/Game/Dune/Systems/Building/Widgets/W_CanBuildIndicator.W_CanBuildIndicator_C:'
local verdict = { can = nil, at = -math.huge, hooked = false, nextTry = 0 }
function M.verdict()
    local now = os.clock()
    if not verdict.hooked and now >= verdict.nextTry then
        verdict.nextTry = now + 5
        verdict.hooked = pcall(RegisterHook, INDICATOR .. 'ShowCanPlaceIndicator', function(_, can)
            verdict.can, verdict.at = call(function() return can:get() end), os.clock()
        end)
    end
    if now - verdict.at < 0.25 and type(verdict.can) == 'boolean' then return verdict.can end
end

-- A ghost maker. log(text) is told once if the build material cannot be had. options.silent: the meshes are drawn by a
-- ControlPointMeshComponent hung on the actor's own part, which stays empty: for meshes the game's ambient sound rules list (a hum
-- plays beside every plain static mesh of those; MODDING-NOTES "Ambient sounds").
function M.new(log, options)
    local self = {}
    local silent = options and options.silent == true
    local pool = {}      -- { path = a StaticMeshActor's path, mesh = the mesh path it shows (nil: none), visible, scale }, in use order
    local materialPath   -- our green copy of the build material (found again by path: no UObject kept)
    local shown, told = false, false
    local poolWorld -- the address of the world the pool's actors are in

    -- The green copy: of the brush handler's material, whose colours the game rewrites as the brush's state changes, so
    -- ours has both set to the "can build" green.
    local function material(pawn, handler)
        local m = find(materialPath)
        if m then return m end
        local base = valid(handler) and call(function() return handler.m_BuildingBrushMaterial end)
        local kml = permanent(KISMET_MATERIAL)
        local mid = valid(base) and kml and call(function() return kml:CreateDynamicMaterialInstance(pawn, base, FName('None'), 0) end)
        if not valid(mid) then return nil end
        local green = canBuildColor()
        call(function() mid:SetVectorParameterValue(FName('ColorWithStability'), green) end)
        call(function() mid:SetVectorParameterValue(FName('ColorWithoutStability'), green) end)
        materialPath = pathOf(mid)
        return mid
    end

    local function spawn(pawn, t)
        local world = call(function() return pawn:GetWorld() end)
        local cls = permanent(MESH_ACTOR)
        if not (valid(world) and cls) then return nil end
        local a = call(function()
            return world:SpawnActor(cls, { X = t.x, Y = t.y, Z = t.z }, { Pitch = 0, Yaw = t.yaw, Roll = 0 })
        end)
        local c = valid(a) and call(function() return a.StaticMeshComponent end)
        if not valid(c) then return nil end
        call(function() c:SetMobility(2) end) -- Movable
        local part
        if silent then
            local own, drawn = c, permanent(SILENT_PART)
            call(function() own:SetCollisionEnabled(0) end)
            c = drawn and call(function() return a:AddComponentByClass(drawn, true, IDENTITY, false) end)
            if not valid(c) then
                call(function() a:K2_DestroyActor() end)
                return nil
            end
            call(function() c:SetMobility(2) end)
            call(function() c:K2_AttachToComponent(own, FName('None'), 0, 0, 0, false) end)
            part = pathOf(c)
        end
        call(function() c.bDisallowNanite = true end)
        call(function() c:SetForceDisableNanite(true) end)
        call(function() c:SetCastShadow(false) end)
        call(function() c:SetCollisionEnabled(0) end)
        return pathOf(a), part
    end

    -- The component that draws ghost e, whose actor is a.
    local function drawnBy(e, a)
        if e.part then return find(e.part) end
        return call(function() return a.StaticMeshComponent end)
    end

    -- The mesh on a ghost, every slot in the build material: setting a mesh gives it back its own materials.
    local function setMesh(c, meshPath, mid)
        local mesh = call(function() return LoadAsset(meshPath) end)
        if not valid(mesh) then return false end
        call(function() c:SetStaticMesh(mesh) end)
        local n = call(function() return c:GetNumMaterials() end) or 1
        for i = 0, math.max(0, n - 1) do call(function() c:SetMaterial(i, mid) end) end
        call(function() c:SetCustomPrimitiveDataFloat(0, 1.0) end) -- as on the game's brush
        return true
    end

    local function componentOf(e)
        local a = e.mesh and find(e.path)
        local c = valid(a) and drawnBy(e, a)
        if valid(c) then return c end
    end

    local function hideOne(e)
        if not e.visible then return end
        e.visible = false
        local c = componentOf(e)
        if c then call(function() c:SetVisibility(false, true) end) end
    end

    -- Hides every ghost, keeping their meshes. Cheap when none is shown.
    function self.hide()
        if not shown then return end
        shown = false
        for _, e in ipairs(pool) do hideOne(e) end
    end

    -- Forgets every ghost and the material copy without looking for any of them: they went with the world (main.lua calls it
    -- when it sees another world, show when it is handed one). A lookup of an object that is gone costs ~34 ms in game, and a
    -- 5x9 car leaves 45 of them.
    function self.forget()
        pool, materialPath, shown, poolWorld = {}, nil, false, nil
    end

    -- Hides every ghost and takes the meshes off them: the preview is gone.
    function self.release()
        shown = false
        for _, e in ipairs(pool) do
            local c = componentOf(e)
            if c then
                call(function() c:SetVisibility(false, true) end)
                call(function() c:SetStaticMesh(nil) end)
            end
            e.mesh, e.visible = nil, false
        end
    end

    -- Shows the tiles ({ mesh (a mesh path), x, y, z, yaw, roll, scale } each: the tile's pivot, its lean about its own X (degrees; 0
    -- when left out), its size as a multiple of the mesh's; scale 1 when left out) and hides the ghosts left over. pawn: for
    -- the world, handler: the player's brush handler (the build material). False when it could not (the ghosts are hidden).
    -- Only SPAWNS_PER_CALL new actors are made per call: with more tiles than actors yet, the second answer is true and the
    -- caller shows again (next frame) to get the rest; until then the ghost is part of the car.
    function self.show(pawn, handler, tiles)
        local world = call(function() return pawn:GetWorld() end)
        local id = valid(world) and call(function() return world:GetAddress() end) or nil
        if id and poolWorld and id ~= poolWorld then self.forget() end
        poolWorld = id or poolWorld
        local mid = material(pawn, handler)
        if not mid then
            if not told then told = true log('ghost: no build material to copy, the car is not previewed') end
            self.hide()
            return false
        end
        shown = true -- from here on a failure hides what was shown
        local spawned, more = 0, false
        for i, t in ipairs(tiles) do
            local e = pool[i]
            local a = e and find(e.path)
            if not valid(a) and spawned >= SPAWNS_PER_CALL then
                more = true
                break
            end
            if not valid(a) then
                local path, part = spawn(pawn, t)
                a = find(path)
                if not valid(a) then self.hide() return false end
                e = { path = path, part = part, scale = 1 } -- a new actor is at the mesh's own size
                pool[i] = e
                spawned = spawned + 1
            end
            local c = drawnBy(e, a)
            if not valid(c) or (e.mesh ~= t.mesh and not setMesh(c, t.mesh, mid)) then self.hide() return false end
            e.mesh = t.mesh
            local size = t.scale or 1 -- a pooled actor is reused for any tile: its size is set whenever it differs
            if e.scale ~= size and call(function() a:SetActorScale3D({ X = size, Y = size, Z = size }) return true end) then e.scale = size end
            call(function()
                a:K2_SetActorLocationAndRotation({ X = t.x, Y = t.y, Z = t.z }, { Pitch = 0, Yaw = t.yaw, Roll = t.roll or 0 }, false, {}, true)
            end)
            if not e.visible then
                e.visible = true
                call(function() c:SetVisibility(true, true) end)
            end
        end
        for i = more and #pool + 1 or #tiles + 1, #pool do hideOne(pool[i]) end
        return true, more
    end

    return self
end

return M
