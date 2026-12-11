-- Portals research probe 9 (DevBridge, READS ONLY): the socket setup of the build groups, which says what a piece of a
-- group snaps to. Groups: Pillar, Pillar_Corner (columns), Wall, Railing, Floor (for comparison).
--   tools/bridge.sh Portals/research/probe9_sockets.lua
-- Each group row's m_SocketSetup (a struct) is printed to two levels: own properties with plain values, arrays by length
-- and their first element's own properties. At most 90 lines per group. RULE: IsValid() before any method call.
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function fname(o) return valid(o) and try(function() return o:GetFName():ToString() end) or '?' end
local function kindOf(p) return try(function() return p:GetClass():GetFName():ToString() end) or '?' end
local groups = StaticFindObject('/Game/Dune/Systems/Building/Data/CDT_BuildableGroupData.CDT_BuildableGroupData')
if not valid(groups) then return 'no group table' end

local lines
local function say(indent, text)
    if lines < 90 then lines = lines + 1 print(indent .. text) end
end

local function plain(v, p)
    if type(v) == 'number' or type(v) == 'boolean' or type(v) == 'string' then return tostring(v) end
    if valid(v) then return '<object ' .. (try(function() return v:GetFullName() end) or '?') .. '>' end
    if type(v) == 'userdata' then
        local s = try(function() return v:ToString() end)
        if type(s) == 'string' then return '"' .. s .. '"' end
        local n = try(function() return v.Name:ToString() end)
        if type(n) == 'string' then return '"' .. n .. '"' end
    end
    return nil
end

local function walk(struct, value, depth, indent)
    if not (valid(struct) and value ~= nil) then return end
    pcall(function()
        struct:ForEachProperty(function(p)
            local name, kind = fname(p), kindOf(p)
            local v = try(function() return value[name] end)
            if kind == 'ArrayProperty' or kind == 'SetProperty' or kind == 'MapProperty' then
                local n = try(function() return #v end)
                say(indent, string.format('%-34s %s x%s', name, kind, tostring(n)))
                if depth > 0 and kind == 'ArrayProperty' and n and n > 0 then
                    local first = try(function() return v[1] end)
                    local inner = try(function() return p:GetInner() end)
                    local st = valid(inner) and try(function() return inner:GetStruct() end)
                    if st and first ~= nil then
                        say(indent .. '  ', '[1]:')
                        walk(st, first, depth - 1, indent .. '    ')
                    end
                end
            elseif kind == 'StructProperty' and depth > 0 then
                local st = try(function() return p:GetStruct() end)
                local s = plain(v, p)
                say(indent, string.format('%-34s %s %s', name, fname(st), s or ''))
                if not s and st then walk(st, v, depth - 1, indent .. '  ') end
            else
                say(indent, string.format('%-34s %-14s %s', name, kind, tostring(plain(v, p))))
            end
        end)
    end)
end

for _, g in ipairs({ 'Pillar', 'Pillar_Corner', 'Wall', 'Railing', 'Floor' }) do
    lines = 0
    local row = try(function() return groups:FindRow(g) end)
    print('== ' .. g .. (row and '' or '  (no row)'))
    if row then
        local ss = try(function() return row.m_SocketSetup end)
        local st = try(function() return groups.RowStruct end)
        local sp
        pcall(function()
            st:ForEachProperty(function(p) if fname(p) == 'm_SocketSetup' then sp = try(function() return p:GetStruct() end) end end)
        end)
        walk(sp, ss, 2, '  ')
    end
end
return 'done'
