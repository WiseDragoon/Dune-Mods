-- Silent view 1.0 (dune-mods). The canonical copy is shared/silent_view.lua; WiseCore carries it in Scripts/shared.
-- Game models drawn beside a placed piece without the hum some of them bring. The game's ambient sound system plays a loop within a few
-- metres of every visible static mesh of the models its rules list, but ignores the parts on its silent list, where WiseCore puts
-- ControlPointMeshComponent (Scripts/main.lua; MODDING-NOTES "Ambient sounds"). So the models hang, as such components, on one StaticMeshActor of the mod's whose own part
-- stays empty. Not on the piece itself: a base's Sub-Fief Console hangs plain copies of its pieces' mesh components on itself, and those
-- hum. Never saved: the mod makes the views again after every load. The Landsraad Hotline uses it; the ATM carries an older version for
-- one model, which goes at its next change.
-- RULE: check valid(o) before using any object from a property or a lookup.
local V = {}

local ACTOR, PART = '/Script/Engine.StaticMeshActor', '/Script/Landscape.ControlPointMeshComponent'
local IDENTITY = { Translation = { X = 0, Y = 0, Z = 0 }, Rotation = { X = 0, Y = 0, Z = 0, W = 1 }, Scale3D = { X = 1, Y = 1, Z = 1 } }

local function call(f) local ok, v = pcall(f) if ok then return v end end
local function valid(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end
local function find(path)
    local o = path and call(function() return StaticFindObject(path) end)
    if valid(o) then return o end
end

-- Draws parts ({ mesh (a path), x, y, z, yaw, roll, scale, solid } each, in the piece's frame; solid: the player bumps into it) at spot
-- { x, y, z, yaw }. `context`: an actor of the world. The view's path, or nil and a reason.
function V.spawn(context, spot, parts)
    local actorClass, partClass, gs = find(ACTOR), find(PART), find('/Script/Engine.Default__GameplayStatics')
    if not (actorClass and partClass and gs) then return nil, 'the game lacks the classes' end
    local q = math.rad(spot.yaw) / 2
    local at = { Translation = { X = spot.x, Y = spot.y, Z = spot.z }, Rotation = { X = 0, Y = 0, Z = math.sin(q), W = math.cos(q) },
        Scale3D = { X = 1, Y = 1, Z = 1 } }
    local v = call(function() return gs:BeginDeferredActorSpawnFromClass(context, actorClass, at, 1, nil, 1) end)
    if not valid(v) then return nil, 'the actor could not be spawned' end
    call(function() gs:FinishSpawningActor(v, at, 1) end)
    local own = valid(v) and call(function() return v.StaticMeshComponent end)
    if not valid(own) then return nil, 'the actor was gone after spawning' end
    call(function() own:SetMobility(2) end) -- Movable: the view follows a moved piece
    call(function() own:SetCollisionProfileName(FName('NoCollision'), true) end)
    for _, p in ipairs(parts) do
        local mesh = call(function() local m = LoadAsset(p.mesh) return m end)
        if not valid(mesh) then mesh = find(p.mesh) end
        local c = valid(mesh) and call(function() return v:AddComponentByClass(partClass, true, IDENTITY, false) end)
        if not valid(c) then
            call(function() v:K2_DestroyActor() end)
            return nil, (valid(mesh) and 'could not add ' or 'could not load ') .. p.mesh:match('[^.]+$')
        end
        call(function() c:SetMobility(2) end)
        call(function() c:SetCollisionProfileName(FName(p.solid and 'BlockAllDynamic' or 'NoCollision'), true) end)
        -- attached by hand: AddComponentByClass leaves a component attached to nothing, at the world's origin
        call(function() c:K2_AttachToComponent(own, FName('None'), 0, 0, 0, false) end)
        call(function()
            c:K2_SetRelativeLocationAndRotation({ X = p.x, Y = p.y, Z = p.z }, { Pitch = 0, Yaw = p.yaw or 0, Roll = p.roll or 0 }, false, {}, false)
        end)
        local s = p.scale or 1
        call(function() c:SetRelativeScale3D({ X = s, Y = s, Z = s }) end)
        call(function() c:SetStaticMesh(mesh) end)
        call(function() c:SetVisibility(true, false) end)
    end
    return call(function() return v:GetFullName():match('^%S+ (.+)$') end)
end

-- Keeps the view on its spot, shown, or hidden and out of the way (on = false: its piece is being moved; solid parts would stop it).
-- False when the view is gone (make another).
function V.update(path, spot, on)
    local v = find(path)
    if not v then return false end
    if call(function() return v.bHidden end) ~= not on then
        call(function() v:SetActorHiddenInGame(not on) end)
        call(function() v:SetActorEnableCollision(on) end)
    end
    if not on then return true end
    local l, r = call(function() return v:K2_GetActorLocation() end), call(function() return v:K2_GetActorRotation() end)
    if not (l and r) then return false end
    local turned = math.abs(((r.Yaw - spot.yaw) + 180) % 360 - 180)
    if math.abs(l.X - spot.x) + math.abs(l.Y - spot.y) + math.abs(l.Z - spot.z) > 1 or turned > 0.5 then
        call(function()
            v:K2_SetActorLocationAndRotation({ X = spot.x, Y = spot.y, Z = spot.z }, { Pitch = 0, Yaw = spot.yaw, Roll = 0 }, false, {}, true)
        end)
    end
    return true
end

-- Turns the lights of a view's models on or off. lights: the name of a material that glows -> what makes it glow, { value, layer } each
-- (layer: the material layer the value belongs to; none for the material's own). Off, a copy with those values at 0 is worn in its place;
-- on, the model's own again. False when it could not be done.
function V.light(path, on, lights)
    local v, partClass, library = find(path), find(PART), find('/Script/Engine.Default__KismetMaterialLibrary')
    if not (v and partClass and library) then return false end
    local done = true
    for _, e in ipairs(call(function() return v:K2_GetComponentsByClass(partClass) end) or {}) do
        local c = call(function() return e:get() end) or e
        local mesh = valid(c) and call(function() return c.StaticMesh end)
        for i = 0, (valid(mesh) and call(function() return c:GetNumMaterials() end) or 0) - 1 do
            local own = call(function() return mesh:GetMaterial(i) end)
            local glow = valid(own) and lights[call(function() return own:GetFName():ToString() end) or '']
            if glow then
                local worn = own
                if not on then
                    worn = call(function() return library:CreateDynamicMaterialInstance(v, own, FName('None'), 0) end)
                    for _, g in ipairs(valid(worn) and glow or {}) do
                        done = call(function()
                            if g.layer then
                                worn:SetScalarParameterValueByInfo({ Name = FName(g.value), Association = 0, Index = g.layer }, 0) -- 0: a layer's value
                            else
                                worn:SetScalarParameterValue(FName(g.value), 0)
                            end
                            return true
                        end) and done
                    end
                end
                done = valid(worn) and call(function() c:SetMaterial(i, worn) return true end) and done or false
            end
        end
    end
    return done
end

function V.remove(path)
    local v = find(path)
    if v then call(function() v:K2_DestroyActor() end) end
end

return V
