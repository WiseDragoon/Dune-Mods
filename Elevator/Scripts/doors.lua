-- The Elevator's shaft doors and hatches: which doors belong to a car's stop, and the work on them (Elevator/research/DOORS_DESIGN.md).
-- No UE4SS calls: tests/doors_test.lua runs it anywhere.
--
-- The game keeps (and saves) every placeable door's state: open or closed, and the door's own "close automatically" setting (game.lua,
-- G.doorState). So nothing here guesses or counts: a wish is worked by reading the state, sending what is missing (the press, the
-- setting) and reading it again. A press does nothing to a door already in that state, so every pass may send everything.
-- The mod works doors ONLY around a car's ride (the user's rule): a departure wishes the doors of the floor being left closed, an
-- arrival those of the floor it stops at open, the ride is the window in which they are pressed, and when it ends the wishes end with
-- it. A short tail after the stop sends the settings (below). A parked car never touches a door, so nothing here can loop.
--
-- To hold a door open the mod switches the door's "close automatically" setting off (the game would shut it 10 s later), after
-- writing the door's position to doors.txt, so a crash or a quit cannot leave a door without the setting. The setting goes back when the
-- car leaves the floor.
local M = {}

M.Z_TOL = 30 -- cm: a door this near a stop's height stands on that floor (doors stand 2 to 4 cm under a console)

-- ---- which doors belong to a stop ---------------------------------------------------------------------------------------
-- The doors and hatches of `list` ({ path, x, y, z, hatch, class } each) that belong to car's stop at height z: on that floor
-- (within Z_TOL), and beside the car's edge within ctx.reach (a door), or inside the car's outline (a hatch); the nearer car owns
-- a door two cars would claim, and on a tie none does. ctx = { cars = { car, ... } (all the cars, `car` among them),
-- beside = function(car, p) -> cm from the car's outline (0 inside), reach = cm }.
function M.pick(list, car, z, ctx)
    local out = {}
    for _, d in ipairs(list) do
        if math.abs(d.z - z) <= M.Z_TOL then
            local best, bestD, tie = nil, math.huge, false
            for _, c in ipairs(ctx.cars) do
                local away = ctx.beside(c, d)
                if (d.hatch and away == 0) or (not d.hatch and away <= ctx.reach) then
                    if away < bestD - 1 then best, bestD, tie = c, away, false
                    elseif away <= bestD + 1 then tie = true end
                end
            end
            if best == car and not tie then out[#out + 1] = d end
        end
    end
    return out
end

-- ---- doors.txt: the doors whose "close automatically" the mod switched off, one "x y z" per line -------------------------
function M.parse(text)
    local list = {}
    for line in (text or ''):gmatch('[^\r\n]+') do
        local x, y, z = line:match('^%s*(%S+)%s+(%S+)%s+(%S+)')
        x, y, z = tonumber(x), tonumber(y), tonumber(z)
        if x and y and z then list[#list + 1] = { x = x, y = y, z = z } end
    end
    return list
end

function M.format(list)
    local lines = { '# Elevator: doors whose "close automatically" the mod switched off to keep them open for a parked car.',
        '# One line per door, "<x> <y> <z>". The mod gives them the setting back when their car leaves that floor.' }
    for _, p in ipairs(list) do lines[#lines + 1] = string.format('%.0f %.0f %.0f', p.x, p.y, p.z) end
    return table.concat(lines, '\n') .. '\n'
end

function M.load(path)
    local f = io.open(path, 'r')
    if not f then return '' end
    local text = f:read('a')
    f:close()
    return text
end
function M.save(path, list)
    local f, err = io.open(path, 'w')
    if not f then return nil, err end
    f:write(M.format(list))
    f:close()
    return true
end

-- ---- the work -----------------------------------------------------------------------------------------------------------
-- Two kinds of work, in two windows:
--   THE RIDE (the car moves): presses only. Opening and closing have no range limit and move nobody. D.wish, D.step (every half second
--     while the car moves), D.release (the ride is over).
--   THE TAIL (a moment after the car stopped): the doors' "close automatically" setting. The game takes it only with the player's character
--     within about 10 m of the door, so game.lua moves the character next to a far door for the call and back (G.hop). That is safe only
--     with the character standing on something at rest and no key held: during a ride (or at its start, with the key still down) it left
--     riders falling, jumping, or with the hotbar slot of the floor key equipped (the user's reports 2026-12-13). D.settle, D.giveUp.
-- A door the car opened gets its setting switched off in the tail (it is open by then; the game would shut it ~10 s after it opened); a
-- door the car shut gets the setting back on if the mod had switched it off. A setting the player turned off is never touched.
-- env (game.lua and main.lua fill it; the tests fake it):
--   check(path) -> true | nil (door gone) | false, why (this door cannot be worked) | false, why, true (no door can: no native helper)
--   state(path) -> { open, auto } (G.doorState) | nil (door gone) | false, why (unreadable: it is left alone)
--   press(path, 'Open'|'Close') -> true (the game took it) | false, why (it refused: something in the doorway) | nil (door gone) |
--                  'later', why (it could not be asked at all: no character...)
--   autoClose(path, value, hop) -> true (sent) | false (not sent) | nil (door gone); then true when the character was moved next to
--                  the door for the call; then a note (game.lua, G.hop). `hop` says whether it may be moved (the first pass of a tail).
--   locate(x, y, z) -> path of the door standing there, or nil (only for letGo)
--   store(list) -> true when doors.txt was written with the list ({ x, y, z } each)
--   fault(why)                             no door can be worked: the caller switches the feature off
--   log(text)
-- A record: { x, y, z, path, class, hatch, want = 'open' | 'closed' | nil (a press still to see done), token (the car that wished it),
-- settle = 'off' | 'on' | nil (a setting still to send in the tail), off (the mod switched its setting off: listed in doors.txt),
-- said = { [what] = true } (the lines already written for this wish: each is written once) }.
function M.new(env)
    local D = { records = {} }
    local log = env.log

    local function key(x, y, z) return string.format('%.0f %.0f %.0f', x, y, z) end
    local function label(r) return string.format('%s at %.0f %.0f %.0f', (r.class or 'door'):gsub('^BP_', ''):gsub('_C$', ''), r.x, r.y, r.z) end
    local function say(r, what, text)
        r.said = r.said or {}
        if r.said[what] then return end
        r.said[what] = true
        log(label(r) .. ': ' .. text)
    end

    local function store()
        local list = {}
        for _, r in pairs(D.records) do
            if r.off then list[#list + 1] = { x = r.x, y = r.y, z = r.z } end
        end
        table.sort(list, function(a, b) if a.x ~= b.x then return a.x < b.x end if a.y ~= b.y then return a.y < b.y end return a.z < b.z end)
        if not env.store(list) then log('doors.txt could not be written') return false end
        return true
    end

    -- Drops a record nothing is wanted of any more.
    local function tidy(k)
        local r = D.records[k]
        if r and not r.want and not r.settle and not r.off then D.records[k] = nil end
    end
    -- The door is gone: its record too.
    local function forget(k)
        local r = D.records[k]
        if not r then return end
        D.records[k] = nil
        if r.off then store() end
    end

    -- doors.txt at the start: doors whose setting is off from before. Nothing is wished: the next departure from their floor sets them right.
    function D.load(text)
        for _, p in ipairs(M.parse(text)) do
            local k = key(p.x, p.y, p.z)
            D.records[k] = D.records[k] or { x = p.x, y = p.y, z = p.z, off = true }
        end
    end

    -- A new world: no wish and no path survives; the doors that are off stay listed.
    function D.reset()
        for k, r in pairs(D.records) do
            r.want, r.settle, r.token, r.path, r.opened = nil, nil, nil, nil, nil
            if not r.off then D.records[k] = nil end
        end
    end

    -- Every door of list ({ path, x, y, z, hatch, class } each) is wished open or closed by token (a car).
    function D.wish(list, want, token)
        for _, d in ipairs(list) do
            local k = key(d.x, d.y, d.z)
            local r = D.records[k]
            if not r then
                r = { x = d.x, y = d.y, z = d.z, off = false }
                D.records[k] = r
            end
            r.path, r.class, r.hatch, r.token = d.path, d.class, d.hatch, token
            r.opened = want == 'open'
            if r.want ~= want then r.want, r.said = want, {} end
            r.settle = want == 'open' and 'off' or (r.off and 'on' or nil)
        end
    end

    -- The ride of token is over: its presses end. The settings still to send stay for the tail.
    function D.release(token)
        for k, r in pairs(D.records) do
            if r.token == token then
                r.want, r.token = nil, nil
                tidy(k)
            end
        end
    end

    function D.pending()
        local n = 0
        for _, r in pairs(D.records) do if r.want then n = n + 1 end end
        return n
    end
    function D.settlePending()
        local n = 0
        for _, r in pairs(D.records) do if r.settle then n = n + 1 end end
        return n
    end

    -- Can this door be worked, and what does it read? nil when it is gone (forgotten), false when it is to be left alone.
    local function read(k, r, what)
        local ok, why, everywhere = env.check(r.path)
        if ok == nil then forget(k) return nil end
        if ok == false then
            if everywhere then env.fault(why) return false end
            log(label(r) .. ' cannot be worked: ' .. tostring(why))
            r.want, r.settle = nil, nil
            return false
        end
        local st, stWhy = env.state(r.path)
        if st == nil then forget(k) return nil end
        if st == false then
            log(label(r) .. ' is left alone: ' .. tostring(stWhy))
            r.want, r.settle = nil, nil
            return false
        end
        return st
    end

    -- One pass of the ride over the doors wished: a door not as wanted is pressed (a press on a door already so does nothing).
    function D.step()
        for k, r in pairs(D.records) do
            if r.want and r.path then
                local st = read(k, r)
                if st then
                    local kind = r.want == 'open' and 'Open' or 'Close'
                    if st.open == (r.want == 'open') then
                        log(label(r) .. (st.open and ' is open' or ' is closed'))
                        r.want = nil
                        tidy(k)
                    else
                        local pressed, why = env.press(r.path, kind)
                        if pressed == 'later' then say(r, 'press', kind .. ' could not be asked: ' .. tostring(why)) end
                        if pressed == false then say(r, 'press', kind .. ' refused: ' .. tostring(why)) end
                    end
                end
            end
        end
    end

    -- One pass of the tail: the settings still to send. `hop` (the first pass only) lets the game's call move the character next to a far
    -- door; later passes only read, and send again from where the character is (the game answers within about 1.5 s).
    -- `only` (a car's token): just the doors that car wished (its departure, where the character stands next to them).
    function D.settle(hop, only)
        for k, r in pairs(D.records) do
            if r.settle and r.path and (only == nil or r.token == only) then
                local st = read(k, r)
                if st then
                    if r.settle == 'off' then
                        if not st.open or not st.auto then -- shut (nothing to hold), or its setting is off already (the player's own, or ours from before)
                            r.settle = nil
                            tidy(k)
                        else
                            if not r.off then -- the file first
                                r.off = true
                                if not store() then r.off, r.settle = false, nil end
                            end
                            if r.off then
                                local sent, hopped, note = env.autoClose(r.path, false, hop)
                                if sent == nil then forget(k)
                                else
                                    if hopped then say(r, 'hop', 'the character was moved next to the door and back to send its setting') end
                                    if note then say(r, 'hopnote', 'after that ' .. note) end
                                end
                            end
                        end
                    else -- 'on': the setting the mod had switched off goes back
                        if st.auto then
                            r.settle, r.off = nil, false
                            store()
                            tidy(k)
                        else
                            local sent, hopped, note = env.autoClose(r.path, true, hop)
                            if sent == nil then forget(k)
                            else
                                if hopped then say(r, 'hop', 'the character was moved next to the door and back to send its setting') end
                                if note then say(r, 'hopnote', 'after that ' .. note) end
                            end
                        end
                    end
                end
            end
        end
    end

    -- The tail is over and some settings did not change: one line each. They stay as they are: a door still listed in doors.txt gets its
    -- setting at the next departure from its floor.
    function D.giveUp()
        for k, r in pairs(D.records) do
            if r.settle then
                say(r, 'setting', 'its "close automatically" setting did not change (the game takes it only with the character within about 10 m of the door, and it could not be moved there)')
                r.settle = nil
                tidy(k)
            end
        end
    end

    -- A read-only look, well after the stop (the game's own timer would have shut an open door about 10 s after it opened): a door the car
    -- opened whose setting is off and which is shut anyway is logged, once. It touches nothing. It answers one question the live tests
    -- have not: does switching the setting off AFTER the door opened cancel the game's pending close?
    function D.audit()
        for _, r in pairs(D.records) do
            if r.opened and r.off and r.path and not r.want and not r.settle then
                local st = env.state(r.path)
                if type(st) == 'table' and not st.open and not st.auto then
                    say(r, 'shut', 'is shut again after the car stopped, although its "close automatically" setting is off (the game shut it, or a player did)')
                end
            end
        end
    end

    -- The feature is switched off in the settings: every door whose setting the mod switched off gets it back (doors.txt's doors are
    -- found by their position). A record is dropped only when the game's own state reads the setting on again (or the door is gone):
    -- the game ignores the setting from farther than about 10 m while still answering "sent", so a far door stays listed, with one line,
    -- and the next car that leaves its floor (the feature on again) sets it right.
    function D.letGo(hop)
        for k, r in pairs(D.records) do
            if r.off then
                local path = r.path or env.locate(r.x, r.y, r.z)
                if path then
                    local sent = env.autoClose(path, true, hop)
                    local st = sent ~= nil and env.state(path)
                    if sent == nil or st == nil or (type(st) == 'table' and st.auto) then
                        r.want, r.settle, r.token = nil, nil, nil
                        D.records[k] = nil
                    else
                        say(r, 'letgo', 'its "close automatically" setting is still off (the game takes it only with the character within about 10 m of the door): it stays listed in doors.txt')
                    end
                end
            end
        end
        store()
    end

    return D
end

return M
