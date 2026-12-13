-- Research (DevBridge), 2026-12-03: ONE tick of "building with every base's storage", the mod's own supply.tick from
-- the repository, on the live game. Dry unless S.supplyLive is true: the tick runs for real, but game.bring, the
-- message and the build menu refresh only print what they would do (nothing moves).
--   tools/bridge.sh StorageSorter/research/supply_tick_live.lua                       dry
--   tools/bridge.sh -e 'S.supplyLive = true'  then the line above                     LIVE: moves items (ask first)
-- Live, it prints the counts the game builds from before and after, and the trading inventory (must end empty).
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local game = dofile(ROOT .. 'game.lua')
local supply = dofile(ROOT .. 'supply.lua')
local ok, why = game.init(N)
if not ok then return 'init failed: ' .. tostring(why) end
local live = S.supplyLive == true
S.supplyLive = nil -- one live tick per arming

local g = setmetatable({}, { __index = game })
local log = function(text) print('log: ' .. text) end
local warn = function(text) print('warn: ' .. text) end
if not live then
    g.bring = function(ops, src, n, from, dests, fallback, homes)
        print(string.format('  (dry) bring %d of stack %x (%d) to %d destination(s)%s; %d other storage(s) of its base for the rest',
            n, src.id, src.count, #dests, fallback and ' + backpack' or '', #(homes or {})))
        return { got = n, to = dests[1], stuck = 0 }
    end
    g.showMessage = function(text) print('  (dry) message:\n' .. text) return true end
    g.refreshBuildCounts = function() print('  (dry) build menu refresh') end
end

local st = supply.newState()
local seen = S.recipeSeen and S.recipeSeen[#S.recipeSeen] -- the recipe the passive hook last saw (hook_recipe)
if seen and seen.recipe then st.recipe = { recipe = seen.recipe, quality = seen.quality } end
local t = game.buildTarget() or game.craftWindow()
if not t then return 'neither building inside a base nor at a station window of a base' end
local function counts()
    local have, base
    if t.row then
        have, base = game.counts(t.pawn, t.inventories), (game.piece(t.row) or {}).base
    else
        local r = st.recipe and game.recipe(st.recipe.recipe, st.recipe.quality)
        have, base = game.craftCounts(t.pawn, t.totem), r and r.base
    end
    local parts = {}
    for template in pairs(base or {}) do parts[#parts + 1] = game.itemName(template) .. ' ' .. (have[template] or 0) end
    table.sort(parts)
    return table.concat(parts, ', ')
end
print((live and 'LIVE' or 'DRY') .. ' tick, ' .. (t.row and ('building ' .. t.row) or ('crafting ' .. tostring(t.title)
    .. ' (recipe ' .. tostring(st.recipe and st.recipe.recipe) .. ')')) .. '; counted before: ' .. counts())
local started = os.clock()
local said = supply.tick(g, { build = true, craft = true, stock = 100, crafts = 1, logMoves = true }, st, log, warn, os.time())
print(string.format('tick took %.1f ms; said: %s', (os.clock() - started) * 1000, tostring(said)))
if live then
    print('counted after: ' .. counts())
    local ctx = game.context(t.pc, t.pawn)
    local left = ctx and ctx.staging and game.items(t.pawn, ctx.staging)
    print('trading inventory after: ' .. (left and (#left .. ' stack(s)') or 'unreadable'))
end
return live and 'LIVE tick done' or 'dry tick: nothing moved'
