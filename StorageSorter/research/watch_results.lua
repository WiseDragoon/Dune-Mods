-- Research probe (DevBridge): records what the server answers to player actions, to see why one is rejected.
-- Hooks PlayerActionSystemHandler:ClientAfterServerExecuctionDebugResponse (a client RPC; in single-player it runs
-- locally). ActionResult is 104 bytes with one reflected field, so its raw bytes are kept and every string-shaped
-- field (a TArray of UTF-16 characters) in it is decoded. Only reads.
--   S.results = nil; run once to start, then run actions, then:
--   tools/bridge.sh -e 'for _, r in ipairs(S.results) do print(r) end'
--   tools/bridge.sh -e 'for _, h in ipairs(S.resultHooks) do UnregisterHook(h[1], h[2], h[3]) end S.resultHooks = nil'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/native.lua')
if S.resultHooks then return 'already watching' end
S.results = {}
local path = '/Script/DuneSandbox.PlayerActionSystemHandler:ClientAfterServerExecuctionDebugResponse'
local pre, post = RegisterHook(path, function(_, result, handle, dontLog)
    local ok, err = pcall(function()
        local at = result:get():GetStructAddress()
        local raw = N.read(at, 104)
        local texts = {}
        for o = 0, 104 - 16, 8 do
            local a = N.array(raw, o)
            if a.data > 0x10000 and a.count > 1 and a.count <= 512 and a.max >= a.count then
                local w = N.read(a.data, (a.count - 1) * 2)
                if w then texts[#texts + 1] = string.format('+%d "%s"', o, (w:gsub('\0', ''))) end
            end
        end
        S.results[#S.results + 1] = string.format('handle %s, dontLog %s, %s | %s', tostring(handle:get()),
            tostring(dontLog:get()), table.concat(texts, ' '), N.hex(raw))
    end)
    if not ok then S.results[#S.results + 1] = 'ERROR ' .. tostring(err) end
end)
S.resultHooks = { { path, pre, post } }
return 'watching action results'
