-- The pentashield in a portal's opening: one spawned StaticMeshActor of the game's SM_ComBarrier per portal, stretched to fill the gap
-- between the pillars and under the arcs, coloured red or green, and hidden when the portal is off. A visual only: its collision is off,
-- so walking through it and teleporting work (PLAN, "What the code reading settled" 5).
--
-- The mesh (Probe 2, 2026-12-11): x -383..383 (the width), y -39.8..0.2 (thin, the pivot on one face), z -8..508 (the height). The actor is
-- turned to the frame's line (its X along the gap), scaled per axis (MODDING-NOTES "Scaling models": SetActorScale3D on a spawned
-- StaticMeshActor), and moved by half its thickness so the plane of the gate runs through the middle of the shield.
-- The colour: its material has the vector parameter `Shield Color` (MODDING-NOTES "Recolouring a prop's material"): a dynamic copy of
-- the material in slot 0, the table with a lowercase `r` and capitals G, B, A (anything else leaves R at 0).
-- Nothing is kept but the actors' paths: an actor of another world is not looked up (a miss costs ~34 ms; forget() on a map change).
local S = {}

local MESH = '/Game/Dune/Effects/Abilities/Pentashield/SM_ComBarrier.SM_ComBarrier'
local ACTOR = '/Script/Engine.StaticMeshActor'
local MESH_W, MESH_H, MESH_BOTTOM, MESH_THICK = 766, 516, -8, 39.8
local TUCK = 6 -- cm: the shield reaches this far into each pillar, so no seam shows
S.COLOURS = {
    green = { r = 0.1, G = 1.0, B = 0.3, A = 1.0 },
    red = { r = 1.0, G = 0.03, B = 0.03, A = 1.0 }, -- the user's red of the Pentashield arena, 2026-12-10
}

local function call(f) local ok, v = pcall(f) if ok then return v end end
local function valid(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end

local shields = {} -- portal key -> { path, sig (where and how big), colour }

local function find(path)
    local a = path and call(function() return StaticFindObject(path) end)
    if valid(a) then return a end
end

-- The shield actor of a portal, or nil (for an ignore list).
function S.actor(key)
    local rec = shields[key]
    return rec and find(rec.path)
end

-- Where and how big the shield of gate g is: { x, y, z, yaw, sx, sy, sz }.
function S.layout(g)
    local sz = g.height / MESH_H
    local r = math.rad(g.line)
    local shift = MESH_THICK / 2 -- the plane through the middle of the thickness (the pivot is on one face, the mesh runs toward -Y)
    return {
        x = g.x - math.sin(r) * shift, y = g.y + math.cos(r) * shift, z = g.z - MESH_BOTTOM * sz,
        yaw = g.line, sx = (2 * g.half + 2 * TUCK) / MESH_W, sy = 1, sz = sz,
    }
end

local function spawn(world, lay)
    local cls = call(function() return StaticFindObject(ACTOR) end)
    local mesh = call(function() return LoadAsset(MESH) end)
    if not (valid(world) and valid(cls) and valid(mesh)) then return nil, 'the shield mesh or the actor class is missing' end
    local a = call(function() return world:SpawnActor(cls, { X = lay.x, Y = lay.y, Z = lay.z }, { Pitch = 0, Yaw = lay.yaw, Roll = 0 }) end)
    local c = valid(a) and call(function() return a.StaticMeshComponent end)
    if not valid(c) then return nil, 'the shield actor could not be spawned' end
    call(function() c:SetMobility(2) end) -- Movable
    call(function() c.bDisallowNanite = true end)
    call(function() c:SetForceDisableNanite(true) end)
    call(function() c:SetCastShadow(false) end)
    call(function() c:SetStaticMesh(mesh) end)
    call(function() c:SetCollisionEnabled(0) end)
    return a
end

-- The colour of the actor's slot 0: a dynamic copy of its material (made once; its parent is the mesh's own), the parameter set on it.
local function paint(a, colour)
    local c = call(function() return a.StaticMeshComponent end)
    if not valid(c) then return false end
    local mat = call(function() return c:GetMaterial(0) end)
    if not valid(mat) then return false end
    local mid = mat
    if call(function() return mat:GetClass():GetFName():ToString() end) ~= 'MaterialInstanceDynamic' then
        mid = call(function() return c:CreateDynamicMaterialInstance(0, mat, FName('None')) end)
    end
    if not valid(mid) then return false end
    return call(function() mid:SetVectorParameterValue(FName('Shield Color'), S.COLOURS[colour]) return true end) == true
end

-- Shows the shield of the portal `key` in gate g, in the colour 'red' or 'green': made when it is missing, moved and scaled when the gate
-- changed, painted when the colour did, shown if it was hidden. `world` is any valid object of the world (the console). Returns true,
-- or false and what is wrong.
function S.show(world, key, g, colour)
    local lay = S.layout(g)
    local sig = string.format('%.1f %.1f %.1f %.1f %.1f %.1f', lay.x, lay.y, lay.z, lay.yaw, lay.sx, lay.sz)
    local rec = shields[key]
    local a = rec and find(rec.path)
    if not a then
        local made, why = spawn(call(function() return world:GetWorld() end), lay)
        if not made then return false, why end
        a = made
        rec = { path = call(function() return a:GetFullName():match('^%S+ (.+)$') end) }
        shields[key] = rec
    end
    if rec.sig ~= sig then
        local ok = call(function()
            a:K2_SetActorLocationAndRotation({ X = lay.x, Y = lay.y, Z = lay.z }, { Pitch = 0, Yaw = lay.yaw, Roll = 0 }, false, {}, true)
            a:SetActorScale3D({ X = lay.sx, Y = lay.sy, Z = lay.sz })
            return true
        end)
        if ok then rec.sig = sig end
    end
    if rec.colour ~= colour then
        if paint(a, colour) then rec.colour = colour else return false, 'the shield could not be coloured' end
    end
    if rec.hidden ~= false then
        call(function() a:SetActorHiddenInGame(false) end)
        rec.hidden = false
    end
    return true
end

-- Hides the shield of the portal `key` (it stays for the next time).
function S.hide(key)
    local rec = shields[key]
    if not rec or rec.hidden == true then return end
    local a = find(rec.path)
    if a then call(function() a:SetActorHiddenInGame(true) end) end
    rec.hidden = true
end

-- Takes away the shields of every portal not in `keep` (a set of keys): the console is gone.
function S.keepOnly(keep)
    for key, rec in pairs(shields) do
        if not keep[key] then
            local a = find(rec.path)
            if a then call(function() a:K2_DestroyActor() end) end
            shields[key] = nil
        end
    end
end

-- Forgets every shield without looking for any: they went with the world.
function S.forget()
    shields = {}
end

-- What is known about a portal's shield, for the log: nil, or { colour, hidden }.
function S.state(key)
    local rec = shields[key]
    return rec and { colour = rec.colour, hidden = rec.hidden }
end

return S
