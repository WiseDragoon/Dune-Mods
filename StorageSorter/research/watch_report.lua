-- Research probe (DevBridge): prints the actions watch_actions.lua recorded, searches each checksum in the watched
-- inventories' memory (before and after the action), and stops watching.
S.watchActions = false
local function find4(raw, value)
    if not raw then return nil end
    local hits, at = {}, 1
    local needle = string.pack('<I4', value)
    while true do
        local i = raw:find(needle, at, true)
        if not i then break end
        hits[#hits + 1] = '+' .. (i - 1)
        at = i + 1
    end
    return #hits > 0 and table.concat(hits, ',') or nil
end
for i, rec in ipairs(S.moves or {}) do
    print(string.format('=== %d: %s%s', i, rec.class, rec.error and ('  ERROR ' .. rec.error) or ''))
    local sums = {}
    for _, f in ipairs(rec.fields or {}) do
        print('  ' .. f)
        local which, v = f:match('%.(m_%a+Checksum) = (%d+)$')
        if which then sums[which] = tonumber(v) end
    end
    for name, shot in pairs(rec.before or {}) do
        local after = (rec.after or {})[name]
        print(string.format('  "%s": before %s | after %s', name, shot.ids, after and after.ids or '?'))
        for which, v in pairs(sums) do
            local b, a = find4(shot.raw, v), after and find4(after.raw, v)
            if b or a then print(string.format('    %s %d: before %s, after %s', which, v, b or '-', a or '-')) end
        end
    end
end
return #(S.moves or {}) .. ' action(s); watching stopped'
