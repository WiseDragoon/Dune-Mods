-- Research (DevBridge), 2026-12-03: runs the repository's crafting-with-every-base code live (Scripts/supply.lua,
-- game.lua, craftcache.lua), with the same hooks and 250 ms loop as main.lua, in DevBridge's Lua state. For trying it
-- without a restart while the installed StorageSorter has CraftFromAllBases=false. Hooks stay until the game restarts;
-- S.craftStop = true makes them do nothing.
--   tools/bridge.sh StorageSorter/research/craft_live.lua
--   tools/bridge.sh -e 'return table.concat(S.craftLog, "\n")'      what it did
-- Each run is a generation: only the newest acts (earlier hooks and loops stay registered but return at once).
S.craftGen = (S.craftGen or 0) + 1
local GEN = S.craftGen
local function off() return S.craftStop or S.craftGen ~= GEN end
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local game = dofile(ROOT .. 'game.lua')
local supply = dofile(ROOT .. 'supply.lua')
assert(game.init(N))
S.craftLog = {}
local function log(t)
    S.craftLog[#S.craftLog + 1] = os.date('%H:%M:%S ') .. t
    if #S.craftLog > 400 then table.remove(S.craftLog, 1) end
end
local warned = {}
local function warn(t) if not warned[t] then warned[t] = true log('WARN ' .. t) end end
local sup = supply.newState()
-- its loans recorded in its own file (never the installed mod's), and picked up again by the next run: a run started
-- over a previous one's loans sent them home (0.8.0 development: three runs left their loans at the new base)
local FILE = 'Z:/tmp/craftloans-harness.txt'
sup.io = { save = function(text)
    local f = io.open(FILE, 'w')
    if not f then return false end
    f:write(text)
    f:close()
    return true
end }
do
    local f = io.open(FILE, 'r')
    if f then
        sup.pending = supply.parseLoans(f:read('a'))
        f:close()
    end
end
-- an earlier run's loans in memory, if it is still around: taken over
if S.craftSup and S.craftSup.loans and #S.craftSup.loans > 0 then
    sup.pending = sup.pending or {}
    for _, l in ipairs(S.craftSup.loans) do
        if l.db then sup.pending[#sup.pending + 1] = { db = l.db, origin = l.origin, originBase = l.originBase, base = l.base } end
    end
end
S.craftSup = sup
local cfg = { build = false, craft = true, logMoves = true }
local function order()
    if off() then return end
    log('click (recipe ' .. tostring(sup.recipe and sup.recipe.recipe) .. ')')
    local ok, err = pcall(supply.order, game, cfg, sup, log, warn, os.time())
    if not ok then log('ERROR ' .. tostring(err)) end
end
local hooks = {
    { 'CraftingPanel:OnRecipeSelected', function(_, id)
        if off() then return end
        local rec
        pcall(function() local v = id:get() rec = { recipe = v.RecipeId.Name:ToString(), quality = v.QualityLevel } end)
        supply.recipeSelected(sup, rec)
        local ok, err = pcall(supply.craftBefore, game, cfg, sup, rec)
        if not ok then log('ERROR ' .. tostring(err)) end
    end, function()
        if off() then return end
        local ok, err = pcall(supply.craftNow, game, cfg, sup, log, warn)
        if not ok then log('ERROR ' .. tostring(err)) end
    end },
    { 'CraftingPanel:OnCraftButtonUsed', order },
    { 'CraftingPanel:OnCraftOneButtonUsed', order },
    { 'CraftingPanel:OnCraftMaxButtonUsed', order },
    { 'CraftingPanel:OnCraftAmountButtonUsed', order },
    { 'CraftingPanel:OnCraftFailed', function(_, e)
        if off() then return end
        local v = '?'
        pcall(function() v = tostring(e:get()) end)
        log('the game says the craft failed: error ' .. v)
    end },
}
local res = {}
for _, h in ipairs(hooks) do res[#res + 1] = h[1]:match('[^:]+$') .. '=' .. tostring((pcall(RegisterHook, '/Script/DuneSandbox.' .. h[1], h[2], h[3]))) end
LoopInGameThreadWithDelay(1, function()
    if off() or not sup.view then return end
    local t0 = os.clock()
    local ok, err = pcall(supply.watchTick, game, sup, warn)
    if not ok then sup.view = nil log('ERROR ' .. tostring(err)) end
    local ms = (os.clock() - t0) * 1000
    S.watchFrames = (S.watchFrames or 0) + 1
    S.watchMs = (S.watchMs or 0) + ms
    if ms > (S.watchMaxMs or 0) then S.watchMaxMs = ms end
end)
LoopInGameThreadWithDelay(250, function()
    if off() then return end
    sup.tickNo = (sup.tickNo or 0) + 1
    local t0 = os.clock()
    local ok, err = pcall(supply.craftTick, game, cfg, sup, log, warn, os.time())
    if not ok then warn('ERROR ' .. tostring(err)) end
    local ms = (os.clock() - t0) * 1000
    if ms > (S.craftMaxMs or 0) then S.craftMaxMs = ms end
end)
return 'generation ' .. GEN .. ' running: ' .. table.concat(res, ' ')
