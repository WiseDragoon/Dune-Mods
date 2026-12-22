-- Test: lists DA_GRP_Tank next to DA_GRP_Sandcrawler in the running tech tree table. Memory only, gone at the next launch.
local DATA = '/Game/Dune/Systems/TechKnowledge/Data/'
local function asset(dir, name)
    local o = StaticFindObject(dir .. name .. '.' .. name)
    assert(o ~= nil and o:IsValid(), name .. ' is not loaded')
    assert(not o:HasAnyFlags(EObjectFlags.RF_NeedLoad) and not o:HasAnyFlags(EObjectFlags.RF_NeedPostLoad), name .. ' is still loading')
    return o
end
local dt = asset(DATA, 'SDT_TechTreeCategories')
local tank = asset(DATA .. 'TechTreeNodes/Vehicles/Groups/', 'DA_GRP_Tank')

local function state()
    local where, at, n, has = nil, 0, 0, false
    dt:FindRow('Vehicles').m_SubCategories:ForEach(function(i, e)
        local count, crawler, there = 0, false, false
        e:get().m_ItemNodes:ForEach(function(k, v)
            count = count + 1
            local name = k:get():GetFName():ToString()
            if name == 'DA_GRP_Sandcrawler' then crawler = true end
            if name == 'DA_GRP_Tank' then there = tostring(v:get()) end
        end)
        if crawler then at, n, has = i, count, there end
    end)
    return at, n, has
end

local at, n, has = state()
print(string.format('before: sub-category %d, %d entries, tank %s', at, n, tostring(has)))
assert(at > 0, 'the Sandcrawler entry was not found')
if not has then
    dt:FindRow('Vehicles').m_SubCategories[at].m_ItemNodes:Add(tank, true)
    at, n, has = state()
    print(string.format('after:  sub-category %d, %d entries, tank %s', at, n, tostring(has)))
end
