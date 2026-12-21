-- Offline test of shared/floor.lua (WiseCore's Scripts/shared/floor.lua: the floor under a point, a line trace straight down) against a fake
-- KismetSystemLibrary. Run from the repository root: lua5.4 tools/floor_test.lua
local passed = 0
local function check(cond, what)
    if not cond then error('FAILED: ' .. what, 2) end
    passed = passed + 1
end

local Obj = {}
Obj.__index = Obj
function Obj:IsValid() return not self.gone end
local function obj(t) return setmetatable(t or {}, Obj) end

local traces, floorZ = {}, 100
local kismet = obj()
function kismet:LineTraceSingle(ctx, from, to, channel, complex, ignore, drawDebug, hit, ignoreSelf, c1, c2, time)
    traces[#traces + 1] = { ctx = ctx, from = from, to = to, channel = channel, ignore = ignore, ignoreSelf = ignoreSelf }
    if floorZ == nil or from.Z < floorZ or to.Z > floorZ then return false end
    hit.ImpactPoint = { X = from.X, Y = from.Y, Z = floorZ }
    return true
end
function StaticFindObject(path) if path == '/Script/Engine.Default__KismetSystemLibrary' then return kismet end end

local floor = dofile((arg and arg[0] or 'tools/floor_test.lua'):gsub('tools/[^/]*$', '') .. 'shared/floor.lua')
local ship = obj()

check(floor.under(ship, 10, 20, 500) == 100, 'the height of the floor under the point')
local t = traces[1]
check(t.ctx == ship and t.from.X == 10 and t.from.Y == 20 and t.from.Z == 800 and t.to.Z == -400 and t.to.X == 10 and t.to.Y == 20,
    'a trace from 3 m over the point to 9 m under it, straight down')
check(t.channel == 0 and t.ignore[1] == ship and #t.ignore == 1 and t.ignoreSelf == true, 'on the visibility channel, past the world context itself')
local other = obj()
check(floor.under(ship, 0, 0, 500, { other }, 50, 450) == 100 and traces[2].ignore[1] == other and traces[2].from.Z == 550 and traces[2].to.Z == 50,
    'another ignore list and another reach')
floorZ = nil
check(floor.under(ship, 0, 0, 0) == nil, 'nothing hit: nil')
floorZ = 100
check(floor.under(nil, 0, 0, 0) == nil and floor.under(obj({ gone = true }), 0, 0, 0) == nil, 'no world context (or a dead one): nil, no trace made')
check(#traces == 3, 'and no trace was made for it')
kismet.gone = true
check(floor.under(ship, 0, 0, 500) == nil, 'the engine\'s library gone: nil')
print('floor_test: ' .. passed .. ' checks passed')
