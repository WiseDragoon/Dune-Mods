-- Research (DevBridge), 2026-12-08, WRITES (the player's own fuel cells are parked and put back; base cells are used): drives ONE real
-- refuel session with the mod's own code (Scripts/refuel.lua + game.fuelOps), a step per call, ops rebuilt every call like the mod
-- does (fresh context, nothing kept between calls but plain data). Header: local MODE, CLASS
--   MODE = 'run'     (begin a session and step it from a 1 Hz loop of its own, like the mod; progress in LOG below; the loop is
--                     one call because a bridge call has no state of its own: globals do not survive it)
--        | 'recover' (the journal's cells found again in the base's storages and put back: the mod's restart recovery)
--        | 'status'  (reads only: where the player's fuel cells are)
--   CLASS = a substring of the vehicle's class, e.g. 'TransportOrnithopter' (the nearest parked one that nobody sits in)
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/'
local JOURNAL = 'Z:/home/wisedragoon/Downloads/Mods/Dune/Dune Launcher/Mods/StorageSorter/fuelcells.txt'
-- the module is loaded in this call (a bridge call has no state of its own); the refuel hook is registered only for a run, whose loop
-- keeps this copy of the module alive and hears the game's answers through it
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local game = dofile(ROOT .. 'game.lua')
local refuel = dofile(ROOT .. 'refuel.lua')
if not game.init(N) then return 'init failed' end
if MODE == 'run' then
    local ok, err = game.hookRefuel()
    if not ok then return 'hook failed: ' .. tostring(err) end
end
local pc, pawn = game.player()
if not (pc and pawn) then return 'no player' end
if not game.onFoot(pc, pawn) then return 'the player is not on foot: nothing done' end
local LOG = 'Z:/tmp/claude-1000/s/241320453777/scratchpad/refuel_session.log'
local function log(text)
    local f = io.open(LOG, 'a')
    if f then f:write(os.date('%H:%M:%S') .. '  ' .. text .. '\n') f:close() end
end
local function journal(list)
    if not list then os.remove(JOURNAL) return true end
    local f = io.open(JOURNAL, 'w')
    if not f then return false end
    f:write(refuel.serialize(list)) f:close()
    return true
end
local function baseRecords()
    local base, seen = {}, {}
    for _, sorter in ipairs(game.sorters()) do
        if sorter.totem and not seen[sorter.totem] then
            seen[sorter.totem] = true
            for _, r in ipairs(game.storages(sorter.totem)) do base[#base + 1] = r end
        end
    end
    return base, next(seen)
end
local function where(ops)
    local own = ops.own()
    local parts = {}
    for _, c in ipairs(own or {}) do parts[#parts + 1] = string.format('slot %d %s %.3f', c.slot, c.template, c.amount) end
    return own and (#parts == 0 and 'no fuel cell in the backpack' or table.concat(parts, '; ')) or 'backpack unreadable'
end
local function freshOps(extra)
    local pc2, pawn2 = game.player()
    if not (pc2 and pawn2 and game.onFoot(pc2, pawn2)) then return nil, 'not on foot' end
    local ctx, cwhy = game.context(pc2, pawn2)
    if not ctx then return nil, tostring(cwhy) end
    local env = { pc = pc2, pawn = pawn2, ctx = ctx, templates = refuel.CELLS, journal = journal }
    for k, v in pairs(extra or {}) do env[k] = v end
    return game.fuelOps(env)
end

if MODE == 'status' then
    local ops, why = freshOps()
    return ops and where(ops) or ('no ops: ' .. tostring(why))
elseif MODE == 'recover' then
    local f = io.open(JOURNAL, 'r')
    if not f then return 'no journal' end
    local text = f:read('a') f:close()
    local entries = refuel.parse(text)
    local ops, why = freshOps({ base = baseRecords() })
    if not ops then return 'no ops: ' .. tostring(why) end
    local back, inPlace, missing = refuel.recover(entries, ops)
    if missing == 0 then journal(nil) end
    return string.format('recovered: %d put back, %d already in place, %d missing; journal %s; %s', back, inPlace, missing,
        missing == 0 and 'deleted' or 'kept', where(ops))
elseif MODE == 'run' then
    local best, bd
    local here = pawn:K2_GetActorLocation()
    for _, v in ipairs(FindAllOf('DuneVehicle') or {}) do
        if v:IsValid() and v:GetClass():GetFName():ToString():find(CLASS, 1, true) then
            local seated = v:GetSeatedCharacters()
            local l = v:K2_GetActorLocation()
            local d = (l.X - here.X) ^ 2 + (l.Y - here.Y) ^ 2
            if not (seated and #seated > 0) and (not bd or d < bd) then best, bd = v, d end
        end
    end
    if not best then return 'no parked ' .. CLASS .. ' without a driver' end
    local path = best:GetFullName():match('^%S+ (.+)$')
    local base, totem = baseRecords()
    local ops, why = freshOps({ vehicle = path, base = base, cells = game.baseFuelCells(pawn, base, refuel.CELLS) })
    if not ops then return 'no ops: ' .. tostring(why) end
    local s, whyNot = refuel.begin(ops)
    if not s then return 'not started: ' .. tostring(whyNot) end
    log(string.format('begun for %s (%.0f m away): %d own cell(s) parked, %d base cells queued', path:match('([^.]+)$'), math.sqrt(bd) / 100, #s.parked, #s.queue))
    log('   ' .. where(ops))
    local finished = false
    LoopInGameThreadWithDelay(1000, function()
        if finished then return end
        local ok, err = pcall(function()
            local ops2, why2 = freshOps({ vehicle = path, fallbacks = function()
                local paths = {}
                for _, r in ipairs(game.storages(totem)) do if r.kind == 'storage' and not r.specialized then paths[#paths + 1] = r.id end end
                return paths
            end })
            if not ops2 then log('tick skipped: ' .. tostring(why2)) return end
            local state = refuel.step(s, ops2)
            log(string.format('step: %s phase %s result %s %s | queue %d | %s', state, s.phase, tostring(s.result), tostring(s.why or ''), #s.queue, where(ops2)))
            if s.cell then log(string.format('   staged %s: %s (started at %.1f)', s.cell.template, tostring(ops2.amount(s.cell.id)), s.start)) end
            if state == 'done' then
                finished = true
                log(string.format('DONE: result %s, stuck %d, journal %s', tostring(s.result), s.stuck, io.open(JOURNAL) and 'STILL THERE' or 'gone'))
            end
        end)
        if not ok then
            log('ERROR in a tick: ' .. tostring(err))
            local ops3 = freshOps({ vehicle = path })
            if ops3 then pcall(refuel.abort, s, ops3, 'error') log('aborted after the error; ' .. where(ops3)) end
            finished = true
        end
    end)
    return 'session begun, stepping once a second; progress in ' .. LOG
end
return 'unknown MODE'
