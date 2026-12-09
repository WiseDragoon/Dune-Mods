-- The ghost of a car: its tiles in the game's translucent build material, shown while the platform's build preview is out,
-- where the scan will put them once the platform is built (preview.lua asks main.lua's planner where, and calls show and
-- hide here). StaticMeshActors we spawn, as the car's own tiles and DragBuild's area preview are: Movable, no collision (the
-- grid's line traces, the player and the game's overlap check pass through them), never saved, gone with the world.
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
local BUILDING_SETTINGS = '/Script/DuneSandbox.Default__BuildingSettings'
local MESH_ACTOR = '/Script/Engine.StaticMeshActor'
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

-- A ghost maker. log(text) is told once if the build material cannot be had.
function M.new(log)
    local self = {}
    local pool = {}      -- { path = a StaticMeshActor's path, mesh = the mesh path it shows, nil when hidden }, in use order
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
        call(function() c.bDisallowNanite = true end)
        call(function() c:SetForceDisableNanite(true) end)
        call(function() c:SetCastShadow(false) end)
        call(function() c:SetCollisionEnabled(0) end)
        return pathOf(a)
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
        local c = valid(a) and call(function() return a.StaticMeshComponent end)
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

    -- Shows the tiles ({ mesh (a mesh path), x, y, z, yaw } each: the tile's pivot) and hides the ghosts left over. pawn: for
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
                local path = spawn(pawn, t)
                a = find(path)
                if not valid(a) then self.hide() return false end
                e = { path = path }
                pool[i] = e
                spawned = spawned + 1
            end
            local c = call(function() return a.StaticMeshComponent end)
            if not valid(c) or (e.mesh ~= t.mesh and not setMesh(c, t.mesh, mid)) then self.hide() return false end
            e.mesh = t.mesh
            call(function()
                a:K2_SetActorLocationAndRotation({ X = t.x, Y = t.y, Z = t.z }, { Pitch = 0, Yaw = t.yaw, Roll = 0 }, false, {}, true)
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
