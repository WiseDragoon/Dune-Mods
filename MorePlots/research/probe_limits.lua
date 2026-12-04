-- DevBridge chunk (tools/bridge.sh MorePlots/research/probe_limits.lua): every value MorePlots and its README rely on,
-- read live. Read-only. Uses NativeRead/NativeName (the Storage Sorter's native bridge, given to DevBridge) for the
-- maps UE4SS's Lua can't list. Written 2026-12-02 for build 26983797; offsets are this build's (from reflection).
local function u64(s, o) return (string.unpack('<I8', s, o + 1)) end
local function i32(s, o) return (string.unpack('<i4', s, o + 1)) end
local function offsetOf(struct, name)
    local found
    struct:ForEachProperty(function(p) if fname(p) == name then found = p:GetOffset_Internal() end end)
    return found
end

-- 1. The limit and its per-map overrides (TMap<FName, int32>: 20-byte elements: FName, value, hash next, hash index)
local cls = StaticFindObject('/Script/DuneSandbox.BuildingSettings')
local bs = StaticFindObject('/Script/DuneSandbox.Default__BuildingSettings')
print('m_MaxNumLandclaimSegments = ' .. tostring(bs.m_MaxNumLandclaimSegments) .. '   (the game: 6; its code: 25)')
local function intMap(name)
    local h = NativeRead(bs:GetAddress() + offsetOf(cls, name), 80)
    local data, num, numFree = u64(h, 0), i32(h, 8), i32(h, 0x34)
    local parts = {}
    if data ~= 0 and num > 0 and num < 64 then
        local raw = NativeRead(data, num * 20)
        for i = 0, num - 1 do
            local ci, n, v = string.unpack('<i4i4i4', raw, i * 20 + 1)
            parts[#parts + 1] = NativeName(ci, n) .. ' = ' .. v
        end
    end
    -- with free slots (removed entries) some elements are garbage; none seen so far
    print(name .. ': {' .. table.concat(parts, ', ') .. '}' .. (numFree ~= 0 and ' (has free slots: check by hand)' or ''))
end
intMap('m_MaxLandclaimSegmentsPerMap')
intMap('m_MaxLandclaimVerticalLevelsPerMap')
print('m_StakingUnitExtensionDefaultTimeInSingleplayer = ' .. tostring(bs.m_StakingUnitExtensionDefaultTimeInSingleplayer))
for _, n in ipairs({ 'm_StakingUnitExtensionDefaultTimes', 'm_StakingUnitVerticalExtensionDefaultTimes' }) do
    local t = {}
    bs[n]:ForEach(function(_, e) t[#t + 1] = tostring(e:get()) end)
    print(n .. ' = [' .. table.concat(t, ', ') .. ']')
end

-- 2. Each console's plots: m_LandclaimSegmentsInfo.m_LandclaimSegmentsData, 20-byte FastArray items, grid X/Y at +12
for _, t in ipairs(FindAllOf('DunePlaceableTotem') or {}) do
    if valid(t) then
        local entity = t.EntityId.m_Id
        local at = t:K2_GetActorLocation()
        local h = NativeRead(t:GetAddress() + 0xF30, 16) -- totem +0xE08 (info) +0x128 (the array): reflection, this build
        local data, num = u64(h, 0), i32(h, 8)
        local cells = {}
        if data ~= 0 and num > 0 and num < 200 then
            local raw = NativeRead(data, num * 20)
            for i = 0, num - 1 do
                local _, _, _, gx, gy = string.unpack('<i4i4i4i4i4', raw, i * 20 + 1)
                cells[#cells + 1] = '(' .. gx .. ',' .. gy .. ')'
            end
        end
        print(string.format('console entity %s at (%.0f, %.0f): %d plots %s (reflected count %d)', tostring(entity), at.X,
            at.Y, num, table.concat(cells, ' '), #t.m_LandclaimSegmentsInfo.m_LandclaimSegmentsData))
    end
end

-- 3. Building limits per base by plot count (DT rows: m_BuildableStructureLimitsOnServer, { plots, max } pairs)
local rs = StaticFindObject('/Script/DuneSandbox.BuildableStructureCategoryDataRow')
local off = offsetOf(rs, 'm_BuildableStructureLimitsOnServer')
local dt = StaticFindObject('/Game/Dune/Systems/Building/Data/DT_BuildableStructureCategoryData.DT_BuildableStructureCategoryData')
local rh = NativeRead(dt:GetAddress() + 0x30, 16) -- UDataTable::RowMap (exe-functions.md)
local rdata, rnum = u64(rh, 0), i32(rh, 8)
local rraw = NativeRead(rdata, rnum * 24)
for i = 0, rnum - 1 do
    local ci, n, row = string.unpack('<i4i4I8', rraw, i * 24 + 1)
    local ah = NativeRead(row + off, 16)
    local adata, anum = u64(ah, 0), i32(ah, 8)
    local parts = {}
    if adata ~= 0 and anum > 0 and anum < 64 then
        local araw = NativeRead(adata, anum * 8)
        for j = 0, anum - 1 do
            local p, m = string.unpack('<i4i4', araw, j * 8 + 1)
            parts[#parts + 1] = p .. '->' .. m
        end
    end
    print(string.format('limits %-14s %s', NativeName(ci, n), table.concat(parts, ' ')))
end

-- 4. Taxes
local ts = StaticFindObject('/Script/DuneSandbox.Default__TaxationSettings')
local mult = {}
ts.m_CostMultiplierPerLandclaim:ForEach(function(_, e) mult[#mult + 1] = tostring(e:get()) end)
print('taxation enabled: ' .. tostring(ts.m_bTaxationEnabled) .. ', cost multiplier per plot: [' .. table.concat(mult, ', ') .. ']')
