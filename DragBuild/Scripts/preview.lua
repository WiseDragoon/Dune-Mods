-- DragBuild: the area preview. StaticMeshActors we spawn (Elevator's way: Movable, never saved, gone with the world),
-- one per cell, showing the piece's model in the game's build material, coloured "can build" green.
-- Their collision blocks the Pawn channel only, so the player can walk on them (a roof is built by walking out on its
-- preview), while the camera, the game's aim (Visibility) and its building overlap check (channel 19) see through them.
-- Unused previews are hidden and reused: a destroyed actor lingers as "valid" until the next garbage collection.
return function(G)
    local call, valid, V = G.call, G.valid, G.V
    local M = {}
    local pool = {}        -- { path, at = { x, y, z }, mesh } per preview actor, in use order
    local used = 0         -- how many of the pool are showing
    local materialPath     -- our green copy of the build material (found again by path: no UObject kept)

    local KML = '/Script/Engine.Default__KismetMaterialLibrary'
    local MESH_ACTOR = '/Script/Engine.StaticMeshActor'
    local SPAWNS_PER_CALL = 40 -- new preview actors per call: a big area sweeps in over a few frames, without a stutter

    -- The brush's material is a dynamic copy of MI_Building_Materialization_Brush whose two colours the game rewrites
    -- as the brush's state changes (live, 2026-12-02: ColorWithStability (0, 1, 0.455), ColorWithoutStability (0.08,
    -- 0.21, 0.15)). Copying them at the drag's start gave green once and magenta once; so the previews get a copy of
    -- their own with both colours set to the game's "can build" green.
    local function material()
        return materialPath and G.find(materialPath)
    end
    function M.prepare(st)
        if material() then return end
        local base = st.bh and call(function() return st.bh.m_BuildingBrushMaterial end)
        local kml = G.permanent(KML)
        local mid = valid(base) and kml and call(function()
            return kml:CreateDynamicMaterialInstance(st.pawn, base, FName('None'), 0)
        end)
        if not valid(mid) then return end
        local green = G.canBuildColor()
        call(function() mid:SetVectorParameterValue(FName('ColorWithStability'), green) end)
        call(function() mid:SetVectorParameterValue(FName('ColorWithoutStability'), green) end)
        materialPath = G.pathOf(mid)
    end

    local function setup(a, mesh)
        local c = call(function() return a.StaticMeshComponent end)
        if not valid(c) then return false end
        c:SetMobility(2) -- Movable
        -- Without Nanite, as on the game's own previews (bDisallowNanite): a translucent material can't go through
        -- Nanite, which drew our previews magenta (live, 2026-12-02; MODDING-NOTES "Build previews"). Building meshes
        -- keep their non-Nanite geometry (the game's brush draws them), so this is all they need.
        call(function() c.bDisallowNanite = true end)
        call(function() c:SetForceDisableNanite(true) end)
        c:SetStaticMesh(mesh)
        c:SetCastShadow(false)
        c:SetCollisionEnabled(3)                 -- QueryAndPhysics
        c:SetCollisionObjectType(1)              -- WorldDynamic
        c:SetCollisionResponseToAllChannels(0)   -- ignore everything...
        c:SetCollisionResponseToChannel(2, 2)    -- ...but block Pawn: walkable
        return true
    end

    local function paint(a)
        local c = call(function() return a.StaticMeshComponent end)
        local m = material()
        if not (valid(c) and m) then return end
        local n = call(function() return c:GetNumMaterials() end) or 1
        for i = 0, math.max(0, n - 1) do call(function() c:SetMaterial(i, m) end) end
        call(function() c:SetCustomPrimitiveDataFloat(0, 1.0) end) -- as on the game's brush (its data: 1, 0)
    end

    local function spawn(st, mesh, p, yaw)
        local world = call(function() return st.pawn:GetWorld() end)
        local cls = G.permanent(MESH_ACTOR)
        if not (valid(world) and cls) then return nil end
        local a = call(function()
            return world:SpawnActor(cls, { X = p.x, Y = p.y, Z = p.z }, { Pitch = 0, Yaw = yaw, Roll = 0 })
        end)
        if not valid(a) or not call(function() return setup(a, mesh) end) then return nil end
        return a
    end

    -- Shows a preview at each point (the piece's pivot) with the given yaw; hides the rest of the pool. False when not
    -- all could be shown yet (call again next frame).
    function M.show(st, points, mesh, yaw)
        if not valid(mesh) then
            M.hideAll()
            return true
        end
        local spawned, complete = 0, true
        for n, p in ipairs(points) do
            local slot = pool[n]
            local a = slot and G.find(slot.path)
            if (not a or slot.mesh ~= mesh) and spawned >= SPAWNS_PER_CALL then
                complete = false
                break
            end
            if not a then
                a = spawn(st, mesh, p, yaw)
                spawned = spawned + 1
                if not a then
                    complete = false
                    break
                end
                slot = { path = G.pathOf(a) }
                pool[n] = slot
                paint(a)
            elseif slot.mesh ~= mesh then
                -- A new model gets a new actor: the engine attaches parts for a model (a window's glass, painted
                -- labels) that stay when the actor's mesh changes (window glass stood on every railing preview, the
                -- user 2026-12-02; MODDING-NOTES "Decals after a model swap"). Never looked up again once destroyed.
                call(function() a:K2_DestroyActor() end)
                a = spawn(st, mesh, p, yaw)
                spawned = spawned + 1
                if not a then
                    table.remove(pool, n)
                    complete = false
                    break
                end
                slot.path, slot.at = G.pathOf(a), nil
                paint(a)
            end
            slot.mesh = mesh
            if n > used or not slot.at or slot.at.x ~= p.x or slot.at.y ~= p.y or slot.at.z ~= p.z or slot.yaw ~= yaw then
                call(function()
                    a:K2_SetActorLocationAndRotation(V(p), { Pitch = 0, Yaw = yaw, Roll = 0 }, false, {}, true)
                end)
                slot.at, slot.yaw = { x = p.x, y = p.y, z = p.z }, yaw
            end
            if n > used then
                paint(a) -- this drag's colour
                call(function() a:SetActorHiddenInGame(false) end)
                call(function() a:SetActorEnableCollision(true) end)
            end
        end
        for n = #points + 1, used do
            local a = pool[n] and G.find(pool[n].path)
            if a then
                call(function() a:SetActorHiddenInGame(true) end)
                call(function() a:SetActorEnableCollision(false) end)
            end
        end
        used = math.min(#points, #pool)
        return complete
    end

    function M.hideAll()
        for n = 1, used do
            local a = pool[n] and G.find(pool[n].path)
            if a then
                call(function() a:SetActorHiddenInGame(true) end)
                call(function() a:SetActorEnableCollision(false) end)
            end
        end
        used = 0
    end

    -- The world went away, and the previews with it: forget them without looking them up (a miss costs tens of ms).
    function M.forget()
        pool, used, materialPath = {}, 0, nil
    end

    -- DragBuild stops: remove the previews from the world.
    function M.destroyAll()
        for _, slot in ipairs(pool) do
            local a = G.find(slot.path)
            if a then call(function() a:K2_DestroyActor() end) end
        end
        M.forget()
    end

    return M
end
