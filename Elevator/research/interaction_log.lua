-- Research (DevBridge): log how the game runs interactions. Read-only: post-hooks that record, never change anything.
-- Install: tools/bridge.sh Elevator/research/interaction_log.lua
-- Report:  tools/bridge.sh -e 'return S.ilog()'
-- Remove:  tools/bridge.sh -e 'return S.iunhook()'
-- For each event it keeps a count per interaction class and the first 3 samples: whether `self` is the class default
-- (Default__) or an object made for this use, its outer, its target, input context and text.
local FNS = { 'OnStartInteraction', 'OnCompleteInteraction', 'OnCancelInteraction', 'CanActivateInteraction',
    'GetDisplayNameArguments', 'OnInteractionProgress' }

S.icounts = S.icounts or {}
S.isamples = S.isamples or {}
S.ihooks = S.ihooks or {}

-- Every kept sample is also appended to a file next to the bridge, so a game restart does not lose it.
local FILE = 'Z:/home/wisedragoon/Downloads/Mods/Dune/Dune Launcher/Mods/DevBridge/bridge/interaction_log.txt'
local function persist(line)
    local f = io.open(FILE, 'a')
    if f then f:write(os.date('!%H:%M:%S ') .. line .. '\n'); f:close() end
end

local function describe(i)
    if not valid(i) then return 'invalid' end
    local d = { full(i) }
    local ok, outer = pcall(function() return i:GetOuter() end)
    d[#d + 1] = 'outer=' .. (ok and valid(outer) and full(outer) or '?')
    local okt, t = pcall(function() return i:GetTargetActor() end)
    d[#d + 1] = 'target=' .. (okt and valid(t) and full(t) or 'none')
    local okc, c = pcall(function() return i.m_InputContext.Name:ToString() end)
    d[#d + 1] = 'context=' .. (okc and c or '?')
    local okx, x = pcall(function() return i.m_DisplayName:ToString() end)
    d[#d + 1] = 'text=' .. (okx and x or '?')
    return table.concat(d, ' | ')
end

for _, fn in ipairs(FNS) do
    local path = '/Script/DuneSandbox.Interaction:' .. fn
    if not S.ihooks[path] then
        local ok, pre, post = pcall(RegisterHook, path, function() end, function(self)
            local i = self:get()
            local cls = valid(i) and fname(i:GetClass()) or '?'
            local key = fn .. ' ' .. cls
            S.icounts[key] = (S.icounts[key] or 0) + 1
            local list = S.isamples[key] or {}
            if #list < 3 then
                list[#list + 1] = string.format('%.2f %s', os.clock(), describe(i))
                S.isamples[key] = list
                persist(key .. ' :: ' .. list[#list])
            end
        end)
        if ok then S.ihooks[path] = { pre, post } else log('hook failed ' .. path .. ': ' .. tostring(pre)) end
    end
end

function S.ilog()
    local keys = {}
    for k in pairs(S.icounts) do keys[#keys + 1] = k end
    table.sort(keys)
    for _, k in ipairs(keys) do
        print(string.format('%5d  %s', S.icounts[k], k))
        for _, s in ipairs(S.isamples[k] or {}) do print('         ' .. s) end
    end
    return #keys .. ' event kinds'
end

function S.iunhook()
    for path, ids in pairs(S.ihooks) do pcall(UnregisterHook, path, ids[1], ids[2]) end
    S.ihooks = {}
    return 'hooks removed'
end

-- Also the player's requests: which target and interaction class the game sends when a key is pressed.
for _, fn in ipairs({ 'ServerRequestStartInteraction', 'ServerRequestExecuteInteraction', 'ServerRequestCancelInteraction' }) do
    local path = '/Script/DuneSandbox.PlayerInteractionComponent:' .. fn
    if not S.ihooks[path] then
        local ok, pre, post = pcall(RegisterHook, path, function(self, data)
            local d = '?'
            pcall(function()
                local v = data:get()
                local t, c = v.Target, v.InteractionClass
                d = 'target=' .. (valid(t) and full(t) or 'none') .. ' | class=' .. (valid(c) and fname(c) or 'none')
            end)
            local key = fn
            S.icounts[key] = (S.icounts[key] or 0) + 1
            local list = S.isamples[key] or {}
            if #list < 6 then
                list[#list + 1] = string.format('%.2f %s', os.clock(), d)
                S.isamples[key] = list
                persist(key .. ' :: ' .. list[#list])
            end
        end, function() end)
        if ok then S.ihooks[path] = { pre, post } else log('hook failed ' .. path .. ': ' .. tostring(pre)) end
    end
end
local n = 0
for _ in pairs(S.ihooks) do n = n + 1 end
return n .. ' interaction hooks installed'
