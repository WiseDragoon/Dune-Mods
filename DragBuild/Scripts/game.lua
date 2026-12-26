-- DragBuild: everything that touches the game. Facts and offsets: DragBuild/research/feasibility.md.
-- House rules (MODDING-NOTES "UE4SS Lua traps"): valid() before any use of an object; no UObject kept across frames
-- (the player is found again by path every frame; classes and class defaults, which the engine never frees, are found
-- once; DATA TABLES are found again each time, G.table: a world load replaces them and a lookup in a freed one crashes
-- the game); typed reflection getters only after checking a property's kind (none are used here).
local G = {}
local TAG = '[DragBuild] '
local DIR = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/[^/]+$')

function G.log(msg) _G.print(TAG .. tostring(msg) .. '\n') end -- _G: the real print, also when loaded from DevBridge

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
G.call, G.valid, G.vec, G.V = call, valid, vec, V

-- The native bridge (NativeCall...): StorageSorter's, built for DragBuild too (dlls/main.dll, registered into
-- DragBuild's Lua state; in DevBridge's, StorageSorter's own registers it). It calls a UFunction with a parameter
-- block it builds itself: needed for SnapToGhost (see G.snapBrush). native.lua is StorageSorter's, copied (build.sh
-- checks they match).
local N
do
    local ok, n = pcall(dofile, DIR .. '/native.lua')
    if ok and type(n) == 'table' and n.available() then N = n end
end
G.native = N ~= nil

local fixed = {}
function G.permanent(path)
    if fixed[path] then return fixed[path] end
    local o = call(function() return StaticFindObject(path) end)
    if valid(o) then fixed[path] = o return o end
end

-- A data table, found again each time it is used (never kept): a world load (a trip to another map) replaces the game's tables and frees the old
-- ones, and a lookup in a freed one crashes the game. That was the crash of 2026-12-12 06:15, a minute after a trip, on switching pieces: G.row looked
-- its row up in a table kept from before the trip. G.row keeps what it reads per piece, so this runs once per new piece. A new address is logged
-- once (it proves a table was replaced).
local tableAt = {}
function G.table(path)
    local o = call(function() return StaticFindObject(path) end)
    if not valid(o) then return nil end
    local at = call(function() return tostring(o:GetAddress()) end)
    if at then
        if tableAt[path] and tableAt[path] ~= at then
            G.log(string.format('the game\'s table %s is another object now (%s, was %s): looked up again', path:match('[^/]+$') or path, at, tableAt[path]))
        end
        tableAt[path] = at
    end
    return o
end

function G.pathOf(o)
    local n = valid(o) and call(function() return o:GetFullName() end)
    return type(n) == 'string' and n:match('^%S+ (.+)$') or nil
end
-- An object by path. Only for paths of this world: a miss costs tens of ms (MODDING-NOTES §5).
function G.find(path)
    local o = path and call(function() return StaticFindObject(path) end)
    if valid(o) then return o end
end

-- ---- the player -------------------------------------------------------------------------------------------------
local pcPath, nextLook = nil, 0
G.worldChanged = false -- set when the controller is gone; the caller drops what it kept for the old world
local function controller()
    if pcPath then
        local pc = G.find(pcPath)
        if pc then return pc end
        pcPath, G.worldChanged = nil, true
    end
    if os.clock() < nextLook then return nil end
    nextLook = os.clock() + 0.5 -- FindFirstOf costs about 0.3 ms: at most twice a second while there is no player
    local pc = call(function() return FindFirstOf('DunePlayerController') end)
    if valid(pc) and call(function() return pc:IsLocalController() end) == true then
        pcPath = G.pathOf(pc)
        return pc
    end
end

-- This frame's player: { pc, pawn, bc (build component), bh (brush handler), brush }, or nil. bc, bh, brush may be nil.
function G.state()
    local pc = controller()
    local pawn = pc and call(function() return pc.Pawn end)
    if not valid(pawn) then return nil end
    local st = { pc = pc, pawn = pawn }
    local bc = call(function() return pawn.m_DuneBuildSystemComponent end)
    if valid(bc) then
        st.bc = bc
        local bh = call(function() return bc.m_BrushHandler end)
        if valid(bh) then
            st.bh = bh
            local b = call(function() return bh.m_BuildableBrush end)
            if valid(b) then st.brush = b end
        end
    end
    return st
end

function G.keyDown(st, name)
    G.keys = G.keys or {}
    G.keys[name] = G.keys[name] or { KeyName = FName(name) }
    return call(function() return st.pc:IsInputKeyDown(G.keys[name]) end) == true
end

-- 0 Structures, 1 Placeables (EBuildingMode), or nil without a brush handler.
function G.mode(st) return st.bh and call(function() return st.bh.m_BuildingMode end) end

function G.brushRow(st)
    return st.brush and call(function() return st.brush.m_BuildableType.Name:ToString() end)
end

-- ---- data tables ---------------------------------------------------------------------------------------------------
local BUILDING_DATA = '/Game/Dune/Systems/Building/Data/CDT_BuildingData.CDT_BuildingData'
local GROUP_DATA = '/Game/Dune/Systems/Building/Data/CDT_BuildableGroupData.CDT_BuildableGroupData'
local rows = {}
-- The world's BuildingCostMultiplier (its SOLO/ServerCustomSettings.ini, read on the class default: 0.2 live on the
-- user's world, 2026-12-03; 0 on 2026-12-12: free building), or nil when unreadable. The game charges a row's cost
-- times it (P.cost).
function G.costMultiplier()
    local s = G.permanent('/Script/DuneSandbox.Default__UserServerCustomSettings')
    local m = s and call(function() return s.BuildingCostMultiplier end)
    if type(m) == 'number' and m >= 0 then return m end
end

-- A building row's facts, cached (the tables don't change during play): { name, group, tier, cost = { item = n } }.
-- The cost is the table's; the world's multiplier is applied where it is used (P.cost, G.costMultiplier), and the
-- game charges and refuses by its own numbers anyway.
function G.row(name)
    if rows[name] ~= nil then return rows[name] or nil end
    local dt = G.table(BUILDING_DATA)
    local r = dt and call(function() return dt:FindRow(name) end)
    if not r then
        rows[name] = false
        return nil
    end
    local info = { name = name, cost = {},
        group = call(function() return r.m_BuildableGroupType.Name:ToString() end),
        tier = call(function() return r.m_BuildableTier.Name:ToString() end) }
    local ksl = G.permanent('/Script/Engine.Default__KismetSystemLibrary')
    local meshPath = ksl and call(function() return ksl:Conv_SoftObjectReferenceToString(r.m_StaticMesh):ToString() end)
    if type(meshPath) == 'string' and meshPath ~= '' then info.meshPath = meshPath end
    local groups = G.table(GROUP_DATA)
    local g = groups and info.group and call(function() return groups:FindRow(info.group) end)
    if g then
        call(function()
            g.m_BuildableTierData:ForEach(function(k, v)
                if k:get().Name:ToString() == info.tier then
                    v:get().m_PlacementCosts:ForEach(function(ik, iv) info.cost[ik:get().Name:ToString()] = iv:get() end)
                end
            end)
        end)
    end
    rows[name] = info
    return info
end

-- ---- the preview's model -------------------------------------------------------------------------------------------
-- The piece's model: the brush's own (what the player sees), else the row's mesh, which the brush has loaded.
function G.brushMesh(st)
    local c = st.brush and call(function() return st.brush.m_ModuleMeshComponent end)
    local m = valid(c) and call(function() return c.StaticMesh end)
    if valid(m) then return m end
    local info = G.row(G.brushRow(st) or '')
    m = info and info.meshPath and G.find(info.meshPath)
    if valid(m) then return m end
end

-- Height of a mesh's top above its pivot (cm), from its bounds.
function G.meshTop(mesh)
    local box = valid(mesh) and call(function() return mesh:GetBoundingBox() end)
    local z = box and call(function() return box.Max.Z end)
    return type(z) == 'number' and z or nil
end

-- A mesh's bounds: minX, maxX (along the piece), maxZ (its top above the pivot), minY, maxY (its depth); nil when unreadable.
function G.meshBounds(mesh)
    local box = valid(mesh) and call(function() return mesh:GetBoundingBox() end)
    local minX = box and call(function() return box.Min.X end)
    local maxX = box and call(function() return box.Max.X end)
    local maxZ = box and call(function() return box.Max.Z end)
    if type(minX) == 'number' and type(maxX) == 'number' and type(maxZ) == 'number' then
        return minX, maxX, maxZ, call(function() return box.Min.Y end), call(function() return box.Max.Y end)
    end
end

-- The brush's current material (the game's translucent build material), for our own copies; else the brush handler's
-- MI_Building_Materialization_Brush (live, 2026-12-02).
function G.brushMaterial(st)
    local c = st.brush and call(function() return st.brush.m_ModuleMeshComponent end)
    local m = valid(c) and call(function() return c:GetMaterial(0) end)
    if valid(m) then return m end
    m = st.bh and call(function() return st.bh.m_BuildingBrushMaterial end)
    if valid(m) then return m end
end

-- The game's "can build" colour for hologram-capable brushes (BuildingSettings.m_CanBuildHologramBrushColors[1]; live:
-- (0, 1, 0.45, 1)), as a FLinearColor table.
function G.canBuildColor()
    local s = G.permanent('/Script/DuneSandbox.Default__BuildingSettings')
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

-- ---- land claims -----------------------------------------------------------------------------------------------
-- The claim (its console) at a point, if the player may use it. The game's own 3D test (height included).
local allowed = {} -- console address -> bool, for the session
function G.claimAt(st, p)
    local tu = G.permanent('/Script/DuneSandbox.Default__TotemUtils')
    local t = tu and call(function() return tu:GetLocationLandclaimTotemImmediate(st.pc, V(p)) end)
    if not valid(t) then return nil end
    local key = call(function() return t:GetAddress() end)
    if not key then return nil end
    if allowed[key] == nil then
        local perm = G.permanent('/Script/DuneSandbox.Default__BaseManagementPermissionUtils')
        allowed[key] = perm and call(function() return perm:IsActorAllowedToAccessLandclaimImmediate(t, st.pawn) end) == true
    end
    if allowed[key] then return t end
end

-- A whole piece inside claims the player may use: every point of its footprint (P.footprint).
function G.allInClaim(st, points)
    for _, p in ipairs(points) do
        if not G.claimAt(st, p) then return false end
    end
    return true
end

-- How a building is turned (degrees), or nil.
function G.buildingYaw(path)
    local b = G.find(path)
    local yaw = b and call(function() return b:K2_GetActorRotation().Yaw end)
    return type(yaw) == 'number' and yaw or nil
end

-- ---- what is built already ---------------------------------------------------------------------------------------
-- The cells ("i,j") of the grid holding a building piece's pivot (within 100 cm), within span cells of the start: for
-- a floor grid the pieces on its level, for a wall grid the walls, doors... on its plane (a wall turned the other way
-- on the same edge has the same pivot). About 6 ms for 425 pieces (feasibility.md §10): once per drag.
-- overFloors: floors and rooftops don't count. Stairs stand on them with the very same pivot (22 of the user's 44).
local FLAT_CM = 100 -- a floor's or rooftop's top is at most 57 cm over its pivot, the lowest stairs' and ramps' 190
function G.occupied(grid, span, P, overFloors)
    local set = {}
    local icls = G.permanent('/Script/DuneSandbox.DuneInstancedBuildingComponent')
    if not icls then return set end
    for _, b in ipairs(call(function() return FindAllOf('BuildingBase') end) or {}) do
        local l = valid(b) and vec(call(function() return b:K2_GetActorLocation() end))
        -- a building actor's pieces lie within its 100 m square, so its origin is within ~150 m of them
        if l and math.abs(l.x - grid.x) < 20000 and math.abs(l.y - grid.y) < 20000 then
            for _, e in ipairs(call(function() return b:K2_GetComponentsByClass(icls) end) or {}) do
                local comp = e
                if type(e) == 'userdata' and not valid(e) then comp = call(function() return e:get() end) end
                if valid(comp) then
                    local counts -- whether this component's pieces take a cell; asked when the first stands on one
                    for n = 0, (call(function() return comp:GetInstanceCount() end) or 0) - 1 do
                        local t = {}
                        if call(function() return comp:GetInstanceTransform(n, t, true) end) and t.Translation then
                            local p = vec(t.Translation)
                            if p then
                                local i, j = P.cellOf(grid, p)
                                if math.abs(i) <= span and math.abs(j) <= span then
                                    local c = P.cellAt(grid, i, j)
                                    if (p.x - c.x) ^ 2 + (p.y - c.y) ^ 2 + (p.z - c.z) ^ 2 < 100 ^ 2 then
                                        if counts == nil then
                                            local top = overFloors and G.meshTop(call(function() return comp.StaticMesh end))
                                            counts = not top or top > FLAT_CM
                                        end
                                        if counts then set[i .. ',' .. j] = true end
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    return set
end

-- ---- the camera's line of sight ----------------------------------------------------------------------------------
function G.sight(st)
    local cam = call(function() return st.pc.PlayerCameraManager end)
    if not valid(cam) then return nil end
    local from = vec(call(function() return cam:GetCameraLocation() end))
    local rot = call(function() return cam:GetCameraRotation() end)
    local pitch, yaw = call(function() return rot.Pitch end), call(function() return rot.Yaw end)
    if not from or type(pitch) ~= 'number' or type(yaw) ~= 'number' then return nil end
    local p, y = math.rad(pitch), math.rad(yaw)
    return from, { x = math.cos(p) * math.cos(y), y = math.cos(p) * math.sin(y), z = math.sin(p) }
end

function G.pawnAt(st) return vec(call(function() return st.pawn:K2_GetActorLocation() end)) end

-- Where the line of sight (from, unit dir) meets the world within maxCm, on the Visibility channel (the previews
-- ignore it), or nil.
function G.lineOfSight(st, from, dir, maxCm)
    local k = G.permanent('/Script/Engine.Default__KismetSystemLibrary')
    if not k then return nil end
    local to = { x = from.x + dir.x * maxCm, y = from.y + dir.y * maxCm, z = from.z + dir.z * maxCm }
    local hit = {}
    local struck = call(function()
        return k:LineTraceSingle(st.pawn, V(from), V(to), 0, false, {}, 0, hit, true,
            { R = 0, G = 0, B = 0, A = 0 }, { R = 0, G = 0, B = 0, A = 0 }, 0)
    end)
    if struck ~= true then return nil end
    return vec(call(function() return hit.ImpactPoint end))
end

-- ---- messages ----------------------------------------------------------------------------------------------------
-- A Communinet message on screen (StorageSorter's way: the DACNotification row's text is just its argument).
function G.say(text)
    local comm = call(function() return FindFirstOf('CommuninetComponent') end)
    if not valid(comm) then return end
    call(function()
        comm:ClientCommuninetMessage({ Name = FName('DACNotification') }, { Name = FName('WeatherChannel') }, {},
            os.time(), {}, { text })
    end)
    G.log(text)
end

-- ---- hooks: pieces added, refusals, resource amounts -----------------------------------------------------------
G.available = {}      -- item -> amount, from the build menu's answers (base storage counts inside the claim)
G.availableAt = 0     -- when the last answer came (os.clock)
G.lastNative = nil    -- the last piece the game added that DragBuild did not send: { tick, x, y, z, yaw, building }
G.recentNative = {}   -- the last 32 such pieces: { tick, x, y, z }, newest last
G.tick = 0           -- main.lua's frame counter: a hook firing between frames N-1 and N records N-1
local sending = nil   -- during our own send: { answer = code?, added = n }
local hooks = {}

local function hook(path, pre)
    local ok, a, b = pcall(RegisterHook, path, function(...)
        local okp, err = pcall(pre, ...)
        if not okp then G.log('hook error ' .. path .. ': ' .. tostring(err)) end
    end)
    if ok then hooks[#hooks + 1] = { path, a, b } else G.log('could not hook ' .. path .. ': ' .. tostring(a)) end
end

-- Yaw (degrees, -180..180) of a rotation quaternion turned about Z only. The game sent -10, not 350, for such a wall.
local function quatYaw(q)
    local y = math.deg(2 * math.atan(q.z, q.w)) % 360
    if y > 180 then y = y - 360 end
    return y
end

function G.start()
    -- Every piece the building component adds: ours (counted while sending) or the game's own (a click).
    hook('/Script/DuneSandbox.BuildingPlayerCharacterComponent:OnBuildingPieceAdded', function(_, comp, index)
        if sending then
            sending.added = sending.added + 1
            return
        end
        local c, i = comp:get(), index:get()
        if not valid(c) then return end
        local t = {}
        if not call(function() return c:GetInstanceTransform(i, t, true) end) or not t.Translation then return end
        local p = vec(t.Translation)
        local q = t.Rotation and { z = call(function() return t.Rotation.Z end), w = call(function() return t.Rotation.W end) }
        local owner = call(function() return c:GetOwner() end)
        if p and q and type(q.z) == 'number' and type(q.w) == 'number' and valid(owner) then
            G.lastNative = { tick = G.tick, x = p.x, y = p.y, z = p.z, yaw = quatYaw(q), building = G.pathOf(owner) }
        end
        if p then
            G.recentNative[#G.recentNative + 1] = { tick = G.tick, x = p.x, y = p.y, z = p.z }
            if #G.recentNative > 32 then table.remove(G.recentNative, 1) end
        end
    end)
    -- A refused action is answered here when it asks for a callback (feasibility.md §10).
    for _, fn in ipairs({ 'ClientListenActionResponse', 'ClientListenActionResponseUnreliable' }) do
        hook('/Script/DuneSandbox.PlayerActionSystemHandler:' .. fn, function(_, _, code)
            if sending then sending.answer = code:get() end
        end)
    end
    hook('/Script/DuneSandbox.BuildingSystemAvailableResourcesHandler:ClientUpdateAvailableBuildingResources',
        function(_, _, _, types, amounts)
            local ts, as = {}, {}
            types:get():ForEach(function(_, e) ts[#ts + 1] = e:get().Name:ToString() end)
            amounts:get():ForEach(function(_, e) as[#as + 1] = e:get() end)
            for n = 1, #ts do G.available[ts[n]] = as[n] end
            G.availableAt = os.clock()
        end)
end

function G.stopHooks()
    for _, h in ipairs(hooks) do pcall(UnregisterHook, h[1], h[2], h[3]) end
    hooks = {}
end

-- Asks the build menu's resource list for fresh amounts (they arrive through the hook above).
function G.refreshResources(st)
    local rh = st.bc and call(function() return st.bc.m_AvailableResourcesHandler end)
    if valid(rh) then call(function() rh:UpdateAvailableBuildingResources() end) end
end

-- ---- building one piece --------------------------------------------------------------------------------------------
-- The build action is validated against the game's own preview, not the target cell: the brush must be snapped (its
-- byte +0x360) with a valid ghost and placeable where it stands (AddModule's validator, 0x3283710); only executing it
-- looks at the action's cell (claim, overlaps). Away from the building (an area released over open ground) the brush
-- is not snapped. So the mod snaps it itself onto a free cell next to a built piece, with the three functions the
-- game's per-frame snap (BuildingSystemBrushHandler, 0x3377fe0) calls, in its order: ShowPlacementGhosts around the
-- spot, TraceClosestGhost (radius 100 cm, as the game) to find that ghost, SnapToGhost (which moves the brush there
-- and sets the snapped byte). The game's next frame puts the brush back under the player's aim.
-- True if snapped; else false and why.
-- The ghost instance standing at a cell's pivot (within 10 cm), turned as the cell's piece (within 1 degree):
-- index and component, or nil. For pieces whose body isn't over their pivot, where the trace down misses (a rounded
-- wall's arc is about 1.8 m from it: X -264..289, Y -264..288, live 2026-12-03).
local function ghostAt(gh, cell)
    local h = call(function() return gh.m_GhostBuildingComponent end)
    if not valid(h) then return nil end
    local n = call(function() return h:GetInstanceCount() end) or 0
    for i = 0, n - 1 do
        local t = {}
        if call(function() return h:GetInstanceTransform(i, t, true) end) and t.Translation then
            local p = vec(t.Translation)
            if p and (p.x - cell.x) ^ 2 + (p.y - cell.y) ^ 2 + (p.z - cell.z) ^ 2 < 10 ^ 2 then
                local qz = t.Rotation and call(function() return t.Rotation.Z end)
                local qw = t.Rotation and call(function() return t.Rotation.W end)
                if type(qz) == 'number' and type(qw) == 'number'
                    and math.abs((quatYaw({ z = qz, w = qw }) - cell.yaw + 180) % 360 - 180) < 1 then
                    return i, h
                end
            end
        end
    end
    return nil
end

function G.snapBrush(st, cell, top)
    local gh = st.bc and call(function() return st.bc.m_GhostsHandler end)
    if not (valid(gh) and st.brush) then return false, 'no ghosts handler or preview' end
    local spot = { X = cell.x, Y = cell.y, Z = cell.z + top }
    local from = { X = cell.x, Y = cell.y, Z = cell.z + top + 300 } -- straight down onto the cell: nothing in between
    local to = { X = cell.x, Y = cell.y, Z = cell.z + top - 100 }
    local okS, errS = pcall(function() gh:ShowPlacementGhosts(st.brush, spot, from, { X = 0, Y = 0, Z = -1 }, true) end)
    if not okS then return false, 'ShowPlacementGhosts failed: ' .. tostring(errS) end
    local hit = {} -- FHitResult, filled by UE4SS (an out parameter)
    local okT, found = pcall(function() return gh:TraceClosestGhost(st.brush, from, to, 100, to, hit) end)
    if not okT then return false, 'TraceClosestGhost failed: ' .. tostring(found) end
    local comp, item
    if found == true then
        comp = call(function() return hit.Component:Get() end)
        if not valid(comp) then comp = call(function() return hit.Component end) end
        item = call(function() return hit.Item end)
    else -- nothing under the pivot: the ghost standing there, from the list
        item, comp = ghostAt(gh, cell)
        if not item then return false, 'no ghost on that cell' end
    end
    if not (valid(comp) and type(item) == 'number' and item >= 0) then return false, 'the ghost hit has no component' end
    -- SnapToGhost(BuildingBrushBase, ItemIndex, AttachIndex (int&), Component). UE4SS 3.0.1 can't make this call: for
    -- a by-reference int it keeps the table it requires on the Lua stack, so the next parameter (Component) gets the
    -- table ("Value must be UObject or nil", live 2026-12-02; LuaUObject.cpp, the out-parameter branch `continue`s
    -- without popping). The native bridge builds the block itself.
    if N then
        local fn = G.permanent('/Script/DuneSandbox.BuildingSystemGhostsHandler:SnapToGhost')
        if not fn then return false, 'SnapToGhost not found' end
        local raw, params = N.call(gh, fn, { BuildingBrushBase = N.ptr(st.brush), ItemIndex = N.pack(item, 4),
            AttachIndex = N.pack(0, 4), Component = N.ptr(comp) })
        if not raw then return false, 'SnapToGhost native call: ' .. tostring(params) end
        local target = params.ReturnValue and N.u64(raw, params.ReturnValue.offset) or 0
        if target == 0 then return false, 'SnapToGhost found no building' end
        local flag = N.read(st.brush:GetAddress() + 0x360, 1) -- the snapped byte SnapToGhost sets (0x33738ac)
        if flag ~= '\1' then return false, 'SnapToGhost left the preview unsnapped' end
        return true
    end
    local index = {} -- AttachIndex, an in/out int: UE4SS wants a table and returns it as index.AttachIndex
    local okP, target = pcall(function() return gh:SnapToGhost(st.brush, item, index, comp) end)
    if not okP then return false, 'SnapToGhost failed (no native bridge): ' .. tostring(target) end
    if not valid(target) then return false, 'SnapToGhost found no building' end
    call(function() st.bh.m_SnappedToBuildable = target end)
    if type(index.AttachIndex) == 'number' then call(function() st.bh.m_SnappedToIndex = index.AttachIndex end) end
    return true
end

-- Sends the game's own AddModule action for one cell: the fields a click sends (feasibility.md §9), with the cell's
-- location and turn. The game validates it at that cell (claim, occupancy), charges it, and adds it during the call.
-- Returns 'placed', the refusal code (EBuildingSystemActionResult: 116 = not enough materials ...), or 'error'.
local ADD_MODULE = '/Script/DuneSandbox.BuildingSystemActionAddModule'
function G.addModule(st, buildingPath, row, cell, origin)
    local handler = pcPath and G.find(pcPath .. '.BuildingSystemActionHandler')
    local building = G.find(buildingPath)
    local cls = G.permanent(ADD_MODULE)
    local gh = st.bc and call(function() return st.bc.m_GhostsHandler end)
    if not (handler and building and cls and st.brush and valid(gh)) then return 'error' end
    local act = call(function() return StaticConstructObject(cls, handler) end)
    if not valid(act) then return 'error' end
    local filled = call(function()
        act.m_Instigator = st.pc
        act.m_bIsRequestWithCallback = true -- so a refusal is answered with its reason
        -- (Not read by the server's validator in this build: the 20 m check is the console variable's, see
        -- G.withoutRangeCheck. Set anyway, as the field says what the action wants.)
        act.m_bIgnoreMaxAllowedDistanceSquared = true
        act.m_GhostsHandler = gh
        act.m_BuildableBrush = st.brush
        act.m_BuildableType.Name = FName(row)
        act.m_bIsHologram = false
        act.m_TargetBuilding = building
        act.m_LocationZeroOrigin.X = cell.x
        act.m_LocationZeroOrigin.Y = cell.y
        act.m_LocationZeroOrigin.Z = cell.z
        act.m_RotationYaw = cell.yaw
        act.m_PieceSelectionOrigin = origin
        return true
    end)
    if not filled then return 'error' end
    sending = { added = 0 }
    local ok = pcall(function() handler:ServerPerformAction({ m_ActionMessage = act }) end)
    local s = sending
    sending = nil
    if not ok then return 'error' end
    if s.added > 0 then return 'placed' end
    return s.answer or 'error'
end

-- An area is up to 51 m across, and the server refuses a piece more than 20 m from the character (result 130,
-- refused live 2026-12-02 although the action's m_bIgnoreMaxAllowedDistanceSquared was set). The check runs only while
-- the console variable dw.UseBuildingSystemActionMaxAllowedDistanceCheck is 1 (the shared validator 0x327dd50 reads
-- it, 0xbc72bd0, on every action; the field is never read). So it is switched off around DragBuild's own sends and
-- back on at once: the player's own clicks keep the 20 m reach, and every cell is still checked against the land
-- claim, by the plan and by the game. Runs fn; returns what fn returns.
local RANGE_CVAR = 'dw.UseBuildingSystemActionMaxAllowedDistanceCheck'
function G.withoutRangeCheck(st, fn)
    local k = G.permanent('/Script/Engine.Default__KismetSystemLibrary')
    local before = k and call(function() return k:GetConsoleVariableIntValue(RANGE_CVAR) end)
    if before == 1 then call(function() k:ExecuteConsoleCommand(st.pc, RANGE_CVAR .. ' 0', st.pc) end) end
    local ok, a = pcall(fn)
    if before == 1 then call(function() k:ExecuteConsoleCommand(st.pc, RANGE_CVAR .. ' 1', st.pc) end) end
    if not ok then error(a, 0) end
    return a
end

-- ---- one click (FastBuild's way, NckDotCom, public domain) -------------------------------------------------------
-- The game builds after a hold: a 0.2 s threshold, then 0.875 s for every structure row. Set both to ~0 and a click
-- builds at once. Brushes that place without a hologram (the sub-fief console...) keep the threshold: they place on a
-- short click. The game's values are read once and put back when DragBuild stops.
local SETTINGS = '/Script/DuneSandbox.Default__BuildingSettings'
local FAST = 1 / 1024 -- positive and exactly representable as a float
local timers -- { threshold, default, holds = { key = value } } as the game had them
local lastBrush

function G.oneClick(st)
    local s = G.permanent(SETTINGS)
    if not s then return end
    if not timers then
        timers = { holds = {} }
        timers.threshold = call(function() return s.m_BuildAndFillStartThresholdTimerInSeconds end)
        timers.default = call(function() return s.m_DefaultBuildAndFillTimeInSeconds end)
        if type(timers.threshold) ~= 'number' or type(timers.default) ~= 'number' then
            timers = nil
            return
        end
        call(function()
            s.m_BuildableBuildAndFillHoldTimes:ForEach(function(k, v) timers.holds[k:get()] = v:get() end)
        end)
        call(function() s.m_DefaultBuildAndFillTimeInSeconds = math.min(timers.default, FAST) end)
        call(function()
            for key, value in pairs(timers.holds) do s.m_BuildableBuildAndFillHoldTimes:Find(key):set(math.min(value, FAST)) end
        end)
        G.log(string.format('one click on (the game had: threshold %.3f s, fill %.3f s)', timers.threshold, timers.default))
    end
    -- A brush object is reused for other pieces (both walls of experiment 1 had the same one): check again whenever
    -- the object or its piece changes.
    local address = st and st.brush and call(function() return st.brush:GetAddress() end)
    local which = tostring(address) .. ' ' .. tostring(st and G.brushRow(st))
    if which == lastBrush then return end
    lastBrush = which
    local holo = st and st.brush and call(function() return st.brush:IsHologram() end) == true
    local want = holo and 0 or timers.threshold
    call(function() s.m_BuildAndFillStartThresholdTimerInSeconds = want end)
end

function G.restoreTimers()
    local s = G.permanent(SETTINGS)
    if not (s and timers) then return end
    call(function() s.m_BuildAndFillStartThresholdTimerInSeconds = timers.threshold end)
    call(function() s.m_DefaultBuildAndFillTimeInSeconds = timers.default end)
    call(function()
        for key, value in pairs(timers.holds) do s.m_BuildableBuildAndFillHoldTimes:Find(key):set(value) end
    end)
    timers, lastBrush = nil, nil
    G.log('one click off: the game\'s timers are back')
end

-- ---- the flying vehicles' keys (the game's Controls) ---------------------------------------------------------------
-- Dune's keybind list is Default__KeybindSettings.Keybinds: one { Name, PrimaryKey, SecondaryKey } per binding (125,
-- live 2026-12-03), the list its Controls menu edits. A flying vehicle's ascend and descend are
-- KB_MKB_AirVehicle_Ascend and _Descend (SpaceBar and LeftControl unless changed; IMC_FlyingVehiclePilot maps them
-- through those names). Returns { up = { key names }, down = { key names }, fromGame }, a binding not found falling
-- back to its default.
local KEYBINDS = '/Script/DuneSandbox.Default__KeybindSettings'
function G.vehicleKeys()
    local found = {}
    local ks = G.permanent(KEYBINDS)
    if ks then
        call(function()
            ks.Keybinds:ForEach(function(_, e)
                local b = e:get()
                local n = b.Name:ToString()
                if n == 'KB_MKB_AirVehicle_Ascend' or n == 'KB_MKB_AirVehicle_Descend' then
                    local keys = {}
                    for _, field in ipairs({ 'PrimaryKey', 'SecondaryKey' }) do
                        local name = call(function() return b[field].KeyName:ToString() end)
                        if type(name) == 'string' and name ~= '' and name ~= 'None' then keys[#keys + 1] = name end
                    end
                    if #keys > 0 then found[n] = keys end
                end
            end)
        end)
    end
    return { up = found.KB_MKB_AirVehicle_Ascend or { 'SpaceBar' }, down = found.KB_MKB_AirVehicle_Descend or { 'LeftControl' },
        fromGame = found.KB_MKB_AirVehicle_Ascend ~= nil and found.KB_MKB_AirVehicle_Descend ~= nil }
end

-- ---- line traces (fly landing) -----------------------------------------------------------------------------------
local NO_COLOUR = { R = 0, G = 0, B = 0, A = 0 }
-- Distance (cm) from a point straight down to the first surface on the Visibility channel, up to maxCm; nil if none.
function G.groundBelow(st, p, maxCm)
    local k = G.permanent('/Script/Engine.Default__KismetSystemLibrary')
    if not k then return nil end
    local hit = {}
    local struck = call(function()
        return k:LineTraceSingle(st.pawn, V(p), V({ x = p.x, y = p.y, z = p.z - maxCm }), 0, false, {}, 0, hit, true,
            NO_COLOUR, NO_COLOUR, 0)
    end)
    if struck ~= true then return nil end
    local at = vec(call(function() return hit.ImpactPoint end))
    return at and (p.z - at.z) or nil
end

return G
