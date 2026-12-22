-- Blood Tanks live test through DevBridge: add blood to a tank, see the mod pool it and feed the purifiers, put everything back.
-- blood_test.py runs the steps in order; MODE is set by a line it puts in front of this file:
--   'add'       remembers every tank and purifier, then adds blood to one tank (ML millilitres; default: enough to fill the base's
--               purifiers and leave 1000 ml in the tanks)
--   'check'     what the tanks and purifiers hold now
--   'restore1'  puts the pool back (wait 3 s after it)
--   'restore2'  puts the purifiers back
-- The written amounts are what a Deposit in the tank's window does to the piece (m_CurrentAmount), so the mod sees a deposit.
local function read()
    local tanks, pur = {}, {}
    for _, a in ipairs(FindAllOf('BloodWaterExtractorPlaceable') or {}) do
        if valid(a) and not fname(a):find('Default__') and not a.bHidden and not a.m_bIsHologram then
            local r = { actor = a, base = tostring(a.m_TotemOwnerEntityId.m_Id), id = tostring(a.EntityId.m_Id),
                amount = a.m_CurrentAmount, capacity = a.m_Capacity }
            if a.m_BuildingType.Name:ToString() == 'WC_BloodTank' then tanks[#tanks + 1] = r else pur[#pur + 1] = r end
        end
    end
    table.sort(tanks, function(x, y) return x.id < y.id end)
    return tanks, pur
end

local tanks, pur = read()
if #tanks == 0 then print('no Blood Tank in sight') return end
local base = (S.bloodTest and S.bloodTest.base) or tanks[1].base

local function mine(list)
    local out = {}
    for _, r in ipairs(list) do if r.base == base then out[#out + 1] = r end end
    return out
end
tanks, pur = mine(tanks), mine(pur)

local function show()
    local lo, hi, full, sum = math.huge, -math.huge, 0, 0
    for _, t in ipairs(tanks) do lo, hi = math.min(lo, t.amount), math.max(hi, t.amount) end
    for _, p in ipairs(pur) do
        sum = sum + p.amount
        if p.capacity - p.amount < 1 then full = full + 1 end
    end
    print(string.format('tanks %d, each holds %.0f to %.0f ml', #tanks, lo, hi))
    print(string.format('purifiers %d, full %d, holding %.0f ml in all', #pur, full, sum))
end

if MODE == 'add' then
    if S.bloodTest then print('a test is already open: run restore1 and restore2 first') return end
    local room, saved = 0, { base = base, pool = tanks[1].amount, purifiers = {} }
    for _, p in ipairs(pur) do
        saved.purifiers[p.id] = p.amount
        room = room + math.max(0, p.capacity - p.amount)
    end
    local ml = ML or (math.ceil(room) + 1000)
    S.bloodTest = saved
    show()
    tanks[1].actor.m_CurrentAmount = tanks[1].amount + ml
    print(string.format('added %.0f ml to one tank (purifier room was %.0f ml)', ml, room))
elseif MODE == 'check' then
    show()
elseif MODE == 'restore1' then
    if not S.bloodTest then print('no test open') return end
    tanks[1].actor.m_CurrentAmount = S.bloodTest.pool
    print(string.format('pool put back to %.0f ml', S.bloodTest.pool))
elseif MODE == 'restore2' then
    if not S.bloodTest then print('no test open') return end
    local n = 0
    for _, p in ipairs(pur) do
        local was = S.bloodTest.purifiers[p.id]
        if was then p.actor.m_CurrentAmount = was n = n + 1 end
    end
    print(string.format('%d purifiers put back', n))
    S.bloodTest = nil
else
    print('set MODE to add, check, restore1 or restore2')
end
