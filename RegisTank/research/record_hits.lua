-- Records what each of the player's hits does: the amount, the kind of damage and the time, as the game tells the player's controller.
-- Run it with tools/bridge.sh: the first run starts the recording, the second stops it, takes its hook away and prints what it holds.
-- It only listens. Hit one target, in one go, for some ten seconds.
local HIT = '/Script/DuneSandbox.DunePlayerController:ClientDealtDamage'
if not S.tankHits then
    local rec = { hits = {}, seen = 0 }
    local function get(p) return p:get() end
    local ok, pre, post = pcall(RegisterHook, HIT, function(_, _, amount, crit, shielded, kind, shield)
        rec.seen = rec.seen + 1
        if #rec.hits >= 600 then return end
        local good, h = pcall(function()
            local class = get(kind)
            return { t = os.clock(), amount = get(amount), crit = get(crit), shielded = get(shielded), shield = get(shield),
                kind = valid(class) and class:GetFName():ToString() or '-' }
        end)
        if good then rec.hits[#rec.hits + 1] = h else rec.failed = tostring(h) end
    end)
    if not ok then print('not recording: ' .. tostring(pre)) return end
    rec.pre, rec.post, S.tankHits = pre, post, rec
    print('recording: burn one target for ten seconds, then run this again')
    return
end
local rec = S.tankHits -- (S is what the bridge keeps from one run to the next)
S.tankHits = nil
print('hook taken away: ' .. tostring(pcall(UnregisterHook, HIT, rec.pre, rec.post)))
print(string.format('%d hits seen, %d kept%s', rec.seen, #rec.hits, rec.failed and ', the last one that could not be read: ' .. rec.failed or ''))
local groups, order = {}, {}
for _, h in ipairs(rec.hits) do
    local key = string.format('%s %.2f%s%s', h.kind, h.amount, h.crit and ' crit' or '', h.shielded and ' shielded' or '')
    local g = groups[key]
    if not g then g = { n = 0, sum = 0, first = h.t } groups[key] = g order[#order + 1] = key end
    g.n, g.sum, g.last = g.n + 1, g.sum + h.amount, h.t
end
for _, key in ipairs(order) do
    local g = groups[key]
    local s = g.last - g.first
    print(string.format('%-60s %4d times in %5.2f s%s', key, g.n, s, g.n > 1 and s > 0 and string.format(': one every %.3f s, %.1f a second', s / (g.n - 1), g.sum / g.n * (g.n - 1) / s) or ''))
end
