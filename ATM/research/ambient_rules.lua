-- Research probe (DevBridge), ATM: which of the game's ambient sound rules hit the ATM's models. The rules are the
-- data assets /Game/Dune/Audio/ProceduralEnvironmentRules/PE_* (FcAudioAmbientRuleMatchMesh): m_StaticMeshMatches
-- (FcAudioAmbientRuleMatchMeshProperties: MeshMatch, a soft pointer to a static mesh, or NameMatch, a piece of a mesh
-- name; LocalTransform), m_CheckRadius, m_MaxInstancesWithinRadius, m_bOnlyVisibleMeshes, m_AudioEvents (soft
-- pointers). Soft pointers read as text with KismetSystemLibrary:Conv_SoftObjectReferenceToString. Read-only.
--   tools/bridge.sh ATM/research/ambient_rules.lua
local out = {}
local function say(s) out[#out + 1] = s end
local function call(f) local ok, v = pcall(f) if ok then return v end end
local ksl = StaticFindObject('/Script/Engine.Default__KismetSystemLibrary')
local function softText(v)
    local s = v ~= nil and call(function() return ksl:Conv_SoftObjectReferenceToString(v) end)
    if type(s) ~= 'string' then s = s and call(function() return s:ToString() end) end
    return s or '?'
end
local M = dofile('Z:/home/wisedragoon/Git/dune-mods/ATM/Scripts/models.lua')
local ours = {}
for _, m in ipairs(M.LIST) do if m.kind == 'static' then ours[#ours + 1] = { name = m.name, short = m.path:match('%.([^.]+)$') } end end

local rules = FindAllOf('FcAudioAmbientRuleMatchMesh') or {}
local names = {}
for _, r in ipairs(rules) do
    local rname = fname(r)
    local hits = {}
    local arr = call(function() return r.m_StaticMeshMatches end)
    local n = arr and call(function() return arr:GetArrayNum() end) or 0
    for i = 1, n do
        local e = call(function() return arr[i] end)
        local mesh = e and softText(call(function() return e.MeshMatch end)) or '?'
        local nm = e and call(function() return e.NameMatch:ToString() end) or ''
        for _, o in ipairs(ours) do
            local byMesh = mesh ~= '' and mesh:find(o.short, 1, true)
            local byName = nm ~= '' and o.short:lower():find(nm:lower(), 1, true)
            if byMesh or byName then
                hits[#hits + 1] = string.format('%s (%s %s)', o.name, byMesh and 'mesh' or 'name', byMesh and mesh:match('[^/]+$') or ('"' .. nm .. '"'))
            end
        end
        if i <= 3 then names[#names + 1] = rname .. ': ' .. (mesh ~= '' and mesh:match('[^/]+$') or ('name "' .. nm .. '"')) end
    end
    if #hits > 0 then
        local ev = {}
        local evs = call(function() return r.m_AudioEvents end)
        for i = 1, (evs and call(function() return evs:GetArrayNum() end) or 0) do ev[#ev + 1] = softText(call(function() return evs[i] end)):match('[^/]+$') or '?' end
        say(string.format('*** %s: %s | radius %s, max %s, only visible %s, %d matches | events: %s', rname, table.concat(hits, ', '),
            tostring(call(function() return r.m_CheckRadius end)), tostring(call(function() return r.m_MaxInstancesWithinRadius end)),
            tostring(call(function() return r.m_bOnlyVisibleMeshes end)), n, table.concat(ev, ', ')))
    end
end
say(string.format('%d rules read. A few of their matches, for the format:', #rules))
for i = 1, math.min(8, #names) do say('  ' .. names[i]) end
return table.concat(out, '\n')
