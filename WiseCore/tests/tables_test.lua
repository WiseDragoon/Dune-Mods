-- Offline test for WiseCore/Scripts/tables.lua's setGate (a piece's placement gate): lua5.4 WiseCore/tests/tables_test.lua
-- The game's check classes and a row's check list are faked: classes are objects with an address, the list an array
-- (GetArrayNum, list[i], list[i] = class) like the engine's.
local passed, failed = 0, 0
local function check(cond, what)
    if cond then passed = passed + 1 else failed = failed + 1 print('FAIL: ' .. what) end
end

local function class(address)
    local c = { address = address }
    return setmetatable(c, { __index = function(t, k)
        if k == 'IsValid' then return function() return true end end
        if k == 'GetAddress' then return function() return address end end
    end })
end
local OVERLAP, CLAIM, VEHICLE = class(100), class(200), class(300)
local classes = {
    ['/Script/DuneSandbox.PlaceableCanBePlaced'] = OVERLAP,
    ['/Script/DuneSandbox.InsideLandclaimCanBePlaced'] = CLAIM,
}
function StaticFindObject(path) return classes[path] end

local function row(...)
    local items = { ... }
    local list = setmetatable({}, {
        __index = function(_, k)
            if k == 'GetArrayNum' then return function() return #items end end
            return items[k]
        end,
        __newindex = function(_, k, v) items[k] = v end,
    })
    return { m_CanBePlacedFunctions = list }, items
end

local T = dofile('WiseCore/Scripts/tables.lua')

local r, items = row(OVERLAP)
check(T.setGate(r, 'A', true) == true and items[1] == CLAIM, 'open: the one strict check becomes "inside your base"')
check(T.setGate(r, 'A', true) == false and items[1] == CLAIM, 'opening again changes nothing')
check(T.setGate(r, 'A', false) == true and items[1] == OVERLAP and #items == 1, 'closed: the strict check is back in its place')
check(T.setGate(r, 'A', false) == false and items[1] == OVERLAP, 'closing again changes nothing')
check(T.setGate(r, 'A', true) == true and items[1] == CLAIM, 'it can be opened again')

r, items = row(OVERLAP, VEHICLE)
check(T.setGate(r, 'B', true) == true and #items == 2 and items[1] == VEHICLE and items[2] == VEHICLE,
    'open: with another check in the row, the strict one becomes that one (the list keeps its size)')
check(T.setGate(r, 'B', false) == true and items[1] == OVERLAP and items[2] == VEHICLE, 'closed: the strict check goes back to its slot')

r, items = row(VEHICLE, OVERLAP, OVERLAP)
check(T.setGate(r, 'C', true) == true and items[2] == VEHICLE and items[3] == VEHICLE, 'every strict entry is replaced')
check(T.setGate(r, 'C', false) == true and items[1] == VEHICLE and items[2] == OVERLAP and items[3] == OVERLAP, 'and every one comes back')

-- a row the game rebuilt strict while the gate was meant to be open (a reloaded table): opening works again, no stale slots
local fresh, freshItems = row(OVERLAP)
check(T.setGate(fresh, 'A', true) == true and freshItems[1] == CLAIM, 'a rebuilt strict row is opened again')

r, items = row(VEHICLE)
check(T.setGate(r, 'D', true) == false and T.setGate(r, 'D', false) == false and items[1] == VEHICLE, 'a row without the strict check is left alone')

r, items = row(CLAIM)
check(T.setGate(r, 'E', false) == false and items[1] == CLAIM, 'a row someone else opened (no memory) is not touched when closing')

classes['/Script/DuneSandbox.InsideLandclaimCanBePlaced'] = nil
r = row(OVERLAP)
local ok, err = pcall(T.setGate, r, 'F', true)
check(not ok and tostring(err):find('not found', 1, true), 'missing check classes are an error, not a silent no-op')

print(string.format('WiseCore tables tests: %d checks passed%s', passed, failed > 0 and (', ' .. failed .. ' FAILED') or ''))
os.exit(failed == 0 and 0 or 1)
