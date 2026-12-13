-- Research probe (DevBridge, READS ONLY), 2026-12-10, for the item "Favorite" feature: are an item's database id (static data
-- @112) and its entity id stable? Writes the backpack's slots with both ids to OUT; run it again after moving an item, after a
-- reload and after a game restart, and compare.   tools/bridge.sh StorageSorter/research/snapshot_backpack_ids.lua
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/.claude/worktrees/exciting-leakey-5a18ed/StorageSorter/Scripts/'
local OUT = 'Z:/tmp/claude-1000/s/433261165918/scratchpad/backpack_ids_' .. os.date('%H%M%S') .. '.txt'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local game = dofile(ROOT .. 'game.lua')
if not game.init(N) then return 'init failed' end
local pc, pawn = game.player()
if not (pc and pawn) then return 'no player' end
local inv = game.backpack(pawn)
if not inv then return 'no backpack' end
local items = game.items(pawn, inv)
if not items then return 'unreadable' end
local f = io.open(OUT, 'w')
local function hex(s) return (s:gsub('.', function(c) return string.format('%02x', c:byte()) end)) end
for _, it in ipairs(items) do
    local d = game.item(pawn, it.id)
    f:write(string.format('slot %2d  id %d  db %s  %s x%d\n', it.slot, it.id, d and hex(d.db) or '?', it.template, it.count))
end
f:close()
return OUT .. ' (' .. #items .. ' items)'
