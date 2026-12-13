-- Offline test of Scripts/cranepreview.lua (the Vehicle Service Crane's build preview: its arm, claws and props as ghosts beside the
-- game's preview of its base) against a fake UE4SS: a build handler with a brush and a hologram, the hologram's model, and
-- recorders in the place of the shared ghost's drawing. The lookups are the real shared/ghost.lua's, and the layout is the real
-- game.lua's (meshes with known bounds). Run from the repository root: lua5.4 StorageSorter/tests/cranepreview_test.lua
NativeSharedFolder = function() return 'shared' end
local passed = 0
local function check(cond, what)
    if not cond then error('FAILED: ' .. what, 2) end
    passed = passed + 1
end
local function near(a, b, tol) return math.abs(a - b) < (tol or 0.001) end

-- ---- fake UE4SS ------------------------------------------------------------------------------------------------
local now = 0
os.clock = function() return now / 1000 end
local loops, nextHandle = {}, 1
function LoopInGameThreadWithDelay(ms, fn) local h = nextHandle nextHandle = h + 1 loops[h] = { ms = ms, fn = fn, due = now + ms } return h end
function CancelDelayedAction(h) loops[h] = nil return true end
local function tick(ms) -- the loops run when due; 20 ms steps
    local to = now + ms
    while now < to do
        now = now + 20
        local due = {}
        for h, l in pairs(loops) do if now >= l.due then due[#due + 1] = h end end
        table.sort(due)
        for _, h in ipairs(due) do
            local l = loops[h]
            if l then l.due = now + l.ms l.fn() end
        end
    end
end
local function loopCount() local n = 0 for _ in pairs(loops) do n = n + 1 end return n end

local Obj = {}
Obj.__index = Obj
function Obj:IsValid() return not self.gone end
function Obj:GetFullName() return 'Class ' .. self.path end
local function obj(path, t) t = t or {} t.path = path return setmetatable(t, Obj) end
local byPath = {}
function StaticFindObject(path) return byPath[path] end

-- the crane's meshes, with bounds: each prop's middle is off its pivot
local bounds = {
    c = { Min = { X = -46, Y = -75, Z = 3 }, Max = { X = 47, Y = 76, Z = 203 } },
    d = { Min = { X = -10, Y = -30, Z = 0 }, Max = { X = 158, Y = 82, Z = 81 } },
    toolbox = { Min = { X = -100, Y = -36, Z = 5 }, Max = { X = 101, Y = 37, Z = 97 } },
}
local loaded = {}
function LoadAsset(path)
    if loaded[path] then return loaded[path] end
    local key = path:match('Sets_01_c') and 'c' or path:match('Sets_01_d') and 'd' or path:match('Toolbox') and 'toolbox' or nil
    local m = obj(path, { GetBoundingBox = function() return key and bounds[key] end })
    loaded[path] = m
    return m
end
FName = function(s) return s end

local PLACEABLE = obj('/Script/DuneSandbox.PlaceableBrush')
byPath[PLACEABLE.path] = PLACEABLE
local model = obj('/Game/Hologram.SM_Base', { loc = { X = 1000, Y = 2000, Z = 50 }, yaw = 0, size = 0.75 })
function model:K2_GetComponentLocation() return self.loc end
function model:K2_GetComponentRotation() return { Pitch = 0, Yaw = self.yaw, Roll = 0 } end
function model:K2_GetComponentScale() return { X = self.size, Y = self.size, Z = self.size } end
model.visible = true
function model:IsVisible() return self.visible end
local function row(name) return { Name = { ToString = function() return name end } } end
local hologram = obj('/Game/Hologram', { m_BuildingType = row('WC_VehicleCrane'), SM_Base = model })
local brush = obj('/Game/Brush', { m_PlaceableBlueprint = hologram })
function brush:IsA(c) return c == PLACEABLE end
local pawn = obj('/Game/Pawn')
local handler = obj('/Game/Handler', { m_BuildableBrush = nil })
function handler:GetOwner() return pawn end
local pc = obj('/Game/Controller', { Pawn = pawn })
pawn.m_DuneBuildSystemComponent = obj('/Game/BuildComponent', { m_BrushHandler = handler })
byPath[handler.path] = handler
function FindFirstOf(c) if c == 'DunePlayerController' then return pc end end

-- ---- the layout: the real game.lua's -----------------------------------------------------------------------------
local game = dofile('StorageSorter/Scripts/game.lua')
local layout = game.craneLayout()
check(layout and #layout == 5, 'the crane has five extra parts: the props, the claws and the arm')
check(layout[5].mesh:find('Actuator_01', 1, true) and layout[4].mesh:find('Claws_01', 1, true), 'the arm (the mark) is last, the claws before it')
check(layout[5].yaw == 0 and layout[5].scale == 1 and near(layout[5].at[1], -8.27) and near(layout[5].at[2], -4.34) and near(layout[5].at[3], 226.67),
    'the arm: the numbers found by eye with the user (2026-12-08)')
check(near(layout[4].at[1], -508.27) and near(layout[4].at[2], 18.66) and near(layout[4].at[3], 336.67), 'the claws likewise')
check(game.craneLayout() == layout, 'the layout is made once')

-- the pieces file is the one place the mesh paths are written: every part of the layout resolves to exactly one of its previewMeshes,
-- and it lists nothing else (WiseCore loads them at the main menu for the ghosts)
local pieces = dofile('StorageSorter/WiseCore/pieces.lua')
local crane
for _, p in ipairs(pieces) do if p.row == game.CRANE_ROW then crane = p end end
local listed, used = {}, {}
for _, m in ipairs(crane.previewMeshes) do listed[m] = true end
for _, part in ipairs(layout) do used[part.mesh] = true end
local same = true
for m in pairs(listed) do if not used[m] then same = false end end
for m in pairs(used) do if not listed[m] then same = false end end
check(same and #crane.previewMeshes == #layout, "WiseCore/pieces.lua's previewMeshes are the layout's meshes")

-- a pieces file without a mesh of the layout (or without the file): no layout, and the reason names it; placed cranes are not fitted either
local function copyGame(withPieces)
    local dir = os.tmpname()
    os.remove(dir)
    os.execute('mkdir -p "' .. dir .. '/Scripts" "' .. dir .. '/WiseCore"')
    os.execute('cp StorageSorter/Scripts/*.lua "' .. dir .. '/Scripts/"')
    if withPieces then
        local f = assert(io.open(dir .. '/WiseCore/pieces.lua', 'w'))
        f:write(withPieces)
        f:close()
    end
    return dir
end
local function sub(text) return (text:gsub('SM_Env_Prop_Neut_MotorCrane_Claws_01', 'SM_Env_Prop_Neut_MotorCrane_Claws_02')) end
do
    local original = io.open('StorageSorter/WiseCore/pieces.lua'):read('a')
    local dir = copyGame(sub(original))
    local g = dofile(dir .. '/Scripts/game.lua')
    local l, why = g.craneLayout()
    check(l == nil and why:find('Claws_01', 1, true), 'a piece file lacking the claws: no layout, the reason names the mesh: ' .. tostring(why))
    os.execute('rm -rf "' .. dir .. '"')
    dir = copyGame(nil)
    g = dofile(dir .. '/Scripts/game.lua')
    l, why = g.craneLayout()
    check(l == nil and why:find('pieces.lua', 1, true), 'no piece file: no layout, the reason names the file: ' .. tostring(why))
    os.execute('rm -rf "' .. dir .. '"')
    -- two meshes of one name: neither is taken
    dir = copyGame(original:gsub("(previewMeshes = {)", "%1 '/Game/Other/SM_Env_Prop_Neut_MotorCrane_Claws_01.SM_Env_Prop_Neut_MotorCrane_Claws_01',", 1))
    g = dofile(dir .. '/Scripts/game.lua')
    l, why = g.craneLayout()
    check(l == nil and why:find('Claws_01', 1, true), 'a mesh named twice in the piece file: no layout, the reason names it: ' .. tostring(why))
    os.execute('rm -rf "' .. dir .. '"')
end

-- ---- the tiles: the same parts a placed crane has, turned with the model ---------------------------------------------
local cranepreview = dofile('StorageSorter/Scripts/cranepreview.lua')
local function rot(x, y, deg) local r = math.rad(deg) return math.cos(r) * x - math.sin(r) * y, math.sin(r) * x + math.cos(r) * y end
for _, yaw in ipairs({ 0, 37, -139.39, 180 }) do
    local m = { x = 1000, y = 2000, z = 50, yaw = yaw, scale = 0.75 }
    local tiles = cranepreview.tiles(layout, m)
    check(#tiles == 5, 'five tiles at yaw ' .. yaw)
    for i, t in ipairs(tiles) do
        -- a component attached to the model keeps its relative place: the offset is in the model's scaled, turned frame
        local ox, oy = rot(layout[i].at[1] * 0.75, layout[i].at[2] * 0.75, yaw)
        check(near(t.x, 1000 + ox) and near(t.y, 2000 + oy) and near(t.z, 50 + layout[i].at[3] * 0.75), 'tile ' .. i .. ' at yaw ' .. yaw .. ' stands where its component would')
        check(near(t.yaw, yaw + layout[i].yaw) and near(t.scale, 0.75 * layout[i].scale) and t.mesh == layout[i].mesh, 'tile ' .. i .. ' at yaw ' .. yaw .. ': angle, size and mesh')
    end
    -- the props: the middle of the mesh's bounds is where the layout says in the crane's own frame (real cm), whatever the crane's yaw
    local want = { { 260, 200, bounds.c }, { -214.91, 186.88, bounds.d }, { -183.12, -188.59, bounds.toolbox } }
    for i, w in ipairs(want) do
        local t, b = tiles[i], w[3]
        local cx, cy = (b.Min.X + b.Max.X) / 2, (b.Min.Y + b.Max.Y) / 2
        local dx, dy = rot(cx * t.scale, cy * t.scale, t.yaw) -- the bounds' middle off the mesh's pivot, drawn at the tile's size and angle
        local px, py = rot(w[1], w[2], yaw)
        check(near(t.scale, 1) and near(t.x + dx, 1000 + px, 0.01) and near(t.y + dy, 2000 + py, 0.01),
            'prop ' .. i .. ' at yaw ' .. yaw .. ': the middle of its bounds at its (x, y) in the crane\'s frame')
        -- and its foot on the piece's floor: the model stands 1 cm over it (WiseCore/pieces.lua: model.location z)
        check(near(t.z + b.Min.Z * t.scale, 50 - 1, 0.01), 'prop ' .. i .. ' at yaw ' .. yaw .. ': its lowest point on the piece\'s floor')
    end
end

-- ---- the watcher ---------------------------------------------------------------------------------------------------
local shows, hides, forgets, logs, ghostMakers = {}, 0, 0, {}, 0
local gameVerdict -- the game's placement verdict: nil (none), true or false
local real = dofile('shared/ghost.lua')
local failShow = false
local ghosts = {
    handler = real.handler, placeable = real.placeable,
    verdict = function() return gameVerdict end,
    new = function(log)
        ghostMakers = ghostMakers + 1
        return {
            show = function(p, h, tiles)
                if failShow then error('boom') end
                shows[#shows + 1] = { pawn = p, handler = h, tiles = tiles }
                return true, false
            end,
            hide = function() hides = hides + 1 end,
            forget = function() forgets = forgets + 1 end,
        }
    end,
}
local layoutFails = false
local layoutCalls = 0
cranepreview.install({ ghosts = ghosts, row = game.CRANE_ROW, layout = function() layoutCalls = layoutCalls + 1 if layoutFails then return nil end return layout end,
    log = function(t) logs[#logs + 1] = t end })
local function logged(p) for _, l in ipairs(logs) do if l:find(p, 1, true) then return true end end return false end
check(ghostMakers == 1 and loopCount() == 1, 'installed: one ghost maker, one look loop')

-- no preview out: a look 4 times a second, nothing else
tick(1000)
check(#shows == 0 and loopCount() == 1, 'no preview: nothing shown, no per-frame loop')
-- another piece\'s preview (the sorter): not ours
local other = obj('/Game/Brush2', { m_PlaceableBlueprint = obj('/Game/Hologram2', { m_BuildingType = row('WC_StorageSorter'), SM_Base = model }) })
function other:IsA(c) return c == PLACEABLE end
handler.m_BuildableBrush = other
tick(1000)
check(#shows == 0 and loopCount() == 1, 'the sorter\'s preview: not ours, nothing shown')

-- the crane's preview: a per-frame loop, the ghosts shown with the pawn and the handler
handler.m_BuildableBrush = brush
tick(300)
check(loopCount() == 2, 'the crane\'s preview: a per-frame loop starts')
tick(100)
check(#shows >= 1 and shows[1].pawn == pawn and shows[1].handler == handler and #shows[1].tiles == 5, 'five ghosts shown, with the pawn and the build handler')
check(near(shows[1].tiles[5].x, 1000 + 0.75 * -8.27) and near(shows[1].tiles[5].scale, 0.75), 'the arm at the model, at 0.75 of its size')
check(logged("the crane's arm, claws and props are shown"), 'and the log says so once')
local count = #shows
tick(400)
check(#shows == count, 'the preview did not move: not drawn again')

-- it moves and turns: the ghosts follow
model.loc = { X = 1100, Y = 2050, Z = 50 }
model.yaw = 37
tick(60)
check(#shows == count + 1 and near(shows[#shows].tiles[5].yaw, 37) and near(shows[#shows].tiles[5].x, 1100 + rot(-8.27 * 0.75, -4.34 * 0.75, 37)), 'moved and turned: the ghosts follow at the new angle')

-- the game's preview hidden (the crosshair off any spot): the ghosts are hidden with it after a quarter of a second, not before, and come back
-- with it, at the same place or not
hides = 0
count = #shows
model.visible = false
tick(100)
check(hides == 0 and #shows == count, 'the preview hidden for a moment: the ghosts stay')
tick(300)
check(hides == 1 and logged('refuses the spot or hides its preview'), 'hidden for a quarter of a second: the ghosts are hidden, once, and it is said')
tick(500)
check(hides == 1 and #shows == count, 'and nothing more while it stays hidden')
model.visible = true
tick(60)
check(#shows == count + 1, 'the preview shown again: the ghosts are drawn again, though it did not move')
model.visible = false
tick(60)
model.visible = true
tick(300)
check(hides == 1, 'a flicker of a few frames: the ghosts do not blink')
hologram.bHidden = true
tick(400)
check(hides == 2, 'the hologram actor hidden counts as well')
hologram.bHidden = false
tick(60)
check(#shows == count + 2, 'and the ghosts are back')

-- the game refuses the spot ("Not enough support": the preview stays drawn, red): the ghosts go after a quarter of a second, and come back
-- when the game accepts it; no word from the game (nil) leaves them as they are
hides, count = 0, #shows
gameVerdict = false
tick(100)
check(hides == 0 and #shows == count, 'a refused spot for a moment: the ghosts stay')
tick(300)
check(hides == 1, 'a refused spot for a quarter of a second: the ghosts are hidden')
tick(500)
check(hides == 1 and #shows == count, 'and nothing more while it is refused')
gameVerdict = nil
tick(60)
check(#shows == count + 1, 'no word from the game any more: the ghosts are back')
gameVerdict = false
tick(400)
gameVerdict = true
tick(60)
check(hides == 2 and #shows == count + 2, 'the game accepts the spot: the ghosts are drawn again')

-- a layout that cannot be made (a mesh would not load): said once, tried again after a while, never every frame
layoutFails = true
model.loc = { X = 1200, Y = 2050, Z = 50 }
count, layoutCalls = #shows, 0
tick(100)
check(#shows == count and layoutCalls == 1 and logged('could not be laid out'), 'no layout: no ghost, said')
tick(1500)
check(layoutCalls == 1, 'no layout: not asked again within two seconds')
layoutFails = false
tick(1000)
check(layoutCalls == 2 and #shows == count + 1, 'asked again after two seconds, and shown once it can be made')

-- a drawing that fails: logged once, not asked again until the preview moves
failShow = true
model.loc = { X = 1300, Y = 2050, Z = 50 }
count = #shows
tick(100)
check(#shows == count and logged('preview error'), 'a failing ghost: logged')
local function errorLines() local n = 0 for _, l in ipairs(logs) do if l:find('preview error', 1, true) then n = n + 1 end end return n end
local before = errorLines()
tick(300)
check(before == 1 and errorLines() == 1, 'and not logged again every frame')
failShow = false
model.loc = { X = 1400, Y = 2050, Z = 50 }
tick(60)
check(#shows == count + 1, 'it draws again when the preview moves')

-- the preview is gone: the ghosts hidden, the per-frame loop ended
hides = 0
handler.m_BuildableBrush = nil
tick(100)
check(hides == 1 and loopCount() == 1, 'the preview is gone: ghosts hidden once, the per-frame loop ended')
tick(500)
check(hides == 1 and #shows == count + 1, 'and nothing more')

-- the next preview is shown again from the start, whatever the last was
handler.m_BuildableBrush = brush
count = #shows
tick(400)
check(#shows > count and loopCount() == 2, 'a new preview: shown again')

-- the handler gone (the world was left): the ghosts forgotten, not looked for
forgets, hides = 0, 0
byPath[handler.path] = nil
local findPlayer = FindFirstOf
FindFirstOf = function() return nil end -- no player in the menu
tick(100)
check(forgets == 1 and hides == 0 and loopCount() == 1, 'the world went: ghosts forgotten (not hidden one by one), the loop ended')
FindFirstOf = findPlayer
byPath[handler.path] = handler
handler.m_BuildableBrush = nil

print(string.format('cranepreview_test: %d checks passed', passed))
