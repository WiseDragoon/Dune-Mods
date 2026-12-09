-- What the mod has earned for each dungeon: dungeon_unlocks.txt in the mod's folder (the launcher keeps it when it updates
-- the mod, as it does Elevator's parked.txt). One line per dungeon, "<dungeon> <entry>": the entry of the game's list of best
-- completions that gives the unlock the rule earned (the unlock is the entry + 1). The game does not save it: its own save
-- holds the difficulty that was run, so the list is rebuilt from the save at every load and the mod writes its entries again.
-- One file for the whole game: the game keeps a single save (game.db) per account. No UE4SS calls.
local R = {}

local MAX = 998 -- the rules' DUNGEON_ENTRY_MAX: a bigger number in a hand-edited file is not believed

function R.load(path)
    local records = {}
    local f = io.open(path, 'r')
    if not f then return records end
    for line in f:lines() do
        local name, value = line:match('^%s*([%w_]+)%s+(%d+)%s*$')
        value = tonumber(value)
        if name and value and value >= 1 and value <= MAX then records[name] = math.tointeger(value) end
    end
    f:close()
    return records
end

-- Writes the file whole through a temporary one and a rename, so a game closed halfway leaves the old file. True, or nil and why.
function R.save(path, records)
    local names = {}
    for name in pairs(records) do names[#names + 1] = name end
    table.sort(names)
    local tmp = path .. '.tmp'
    local f, err = io.open(tmp, 'w')
    if not f then return nil, err end
    f:write('# Game Tweaks: the entry of each dungeon in the game\'s list of best completions that the clear-time rule earned (the\n',
        '# unlock is that number + 1). One line per dungeon: "<dungeon> <entry>". Delete a line: that dungeon goes back to what\n',
        '# its saved runs earn at the next start. Delete the file: the same for all.\n')
    for _, name in ipairs(names) do f:write(string.format('%s %d\n', name, records[name])) end
    f:close()
    os.remove(path)
    local ok, why = os.rename(tmp, path)
    if not ok then return nil, why end
    return true
end

return R
