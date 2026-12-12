-- Offline check that G.row never keeps a game data table: after a world load (a trip to another map) the game has other table objects and the old ones
-- are freed, and a lookup in a freed one crashes the game (2026-12-12 06:15, a minute after a trip, on switching pieces). Run from the repository root:
--   lua5.4 DragBuild/tests/tables_test.lua
local G = dofile('DragBuild/Scripts/game.lua')
local passed, failed = 0, 0
local function check(cond, what) if cond then passed = passed + 1 else failed = failed + 1 io.write('FAIL: ' .. what .. '\n') end end

local BUILDING = '/Game/Dune/Systems/Building/Data/CDT_BuildingData.CDT_BuildingData'
local GROUPS = '/Game/Dune/Systems/Building/Data/CDT_BuildableGroupData.CDT_BuildableGroupData'
local function nm(s) return { ToString = function() return s end } end
local function got(v) return { get = function() return v end } end
-- a pair of tables as the game has them at one time: `address` tells the generations apart, `freed` makes any lookup an error (the real one crashes)
local function generation(address, group)
    local gen = { freed = false, lookups = 0 }
    local function table_(rows)
        return { IsValid = function() return true end, GetAddress = function() return address end,
            FindRow = function(_, name)
                gen.lookups = gen.lookups + 1
                if gen.freed then error('lookup in a freed table') end
                return rows(name)
            end }
    end
    gen.building = table_(function(name)
        if name:match('^Piece_') then return { m_BuildableGroupType = { Name = nm(group) }, m_BuildableTier = { Name = nm('Tier1') } } end
    end)
    gen.groups = table_(function(name)
        if name == group then
            return { m_BuildableTierData = { ForEach = function(_, f)
                f(got({ Name = nm('Tier1') }), got({ m_PlacementCosts = { ForEach = function(_, g) g(got({ Name = nm('Stone') }), got(10)) end } }))
            end } }
        end
    end)
    return gen
end

local live = {}
local gone = { IsValid = function() return false end }
function StaticFindObject(path) return live[path] or gone end
local logs = {}
print = function(s) logs[#logs + 1] = s end

local first = generation(1001, 'Foundation')
live[BUILDING], live[GROUPS] = first.building, first.groups
local a = G.row('Piece_A')
check(a and a.group == 'Foundation' and a.cost.Stone == 10, 'a row is read from the tables the game has')
local before = first.lookups
check(G.row('Piece_A') == a and first.lookups == before, 'a row already read is not looked up again')

-- a world load: the game has other tables, the old ones are freed
first.freed = true
local second = generation(2002, 'Wall')
live[BUILDING], live[GROUPS] = second.building, second.groups
local b = G.row('Piece_B')
check(b and b.group == 'Wall' and b.cost.Stone == 10, 'the next piece is read from the new tables, not from the freed ones')
check(second.lookups >= 2, 'both new tables were asked')
local said = table.concat(logs)
check(said:find('CDT_BuildingData', 1, true) and said:find('another object now', 1, true), 'a table that is another object is logged')
check(G.row('Piece_A') == a, 'a piece read before the world load keeps its facts')

-- tables not loaded: no row, no crash
live[BUILDING], live[GROUPS] = nil, nil
check(G.row('Piece_C') == nil, 'no table: no row')

print = _G.print
io.write(string.format('DragBuild tables tests: %d checks passed%s\n', passed, failed > 0 and (', ' .. failed .. ' FAILED') or ''))
if failed > 0 then os.exit(1) end
