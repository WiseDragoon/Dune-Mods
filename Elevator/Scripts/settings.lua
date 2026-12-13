-- The Elevator's mod.ini at start, before anything reads it. No UE4SS calls (tests/settings_test.lua runs it anywhere).
--
-- 1. The Shaft radius setting (ShaftRadius, cm from a 1x1 car's middle) became ShaftTiles (whole tiles beside a car's edge): a user's
--    old value is turned into the new key first (floors.shaftTiles: 800 -> 1, 1500 -> 2), as a line after the old one. The upgrade
--    then takes the user's value for ShaftTiles like any other, and leaves ShaftRadius unused at the end of its section.
-- 2. Scripts/settings_upgrade.lua: the new version's settings, notes and order from mod.ini.default, with every value the user had
--    (a launcher keeps the user's mod.ini when it updates the mod).
local M = {}

local function lines(text)
    local list = {}
    for line in (text:gsub('\r\n', '\n') .. (text:sub(-1) == '\n' and '' or '\n')):gmatch('(.-)\n') do list[#list + 1] = line end
    return list
end

-- text with "ShaftTiles=<n>" added after its "ShaftRadius=<cm>" line (n = tilesFor(cm)), or nil when there is nothing to do: no old
-- line, or the file has ShaftTiles already.
function M.addShaftTiles(text, tilesFor)
    local list, out, cm = lines(text), {}, nil
    for _, line in ipairs(list) do
        if line:match('^%s*ShaftTiles%s*=') then return nil end
        cm = cm or tonumber(line:match('^%s*ShaftRadius%s*=%s*(%d+)'))
    end
    if not cm then return nil end
    for _, line in ipairs(list) do
        out[#out + 1] = line
        if line:match('^%s*ShaftRadius%s*=') then out[#out + 1] = 'ShaftTiles=' .. tilesFor(cm) end
    end
    return table.concat(out, '\n') .. '\n', tilesFor(cm)
end

-- Converts the old key, then upgrades mod.ini from mod.ini.default. `shaftTiles(cm)` is floors.shaftTiles with the cell size. Logs what it did.
function M.start(root, shaftTiles, log)
    local path = root .. '/mod.ini'
    local f = io.open(path, 'rb')
    if f then
        local text = f:read('a')
        f:close()
        local changed, tiles = M.addShaftTiles(text, shaftTiles)
        if changed then
            local w = io.open(path, 'wb')
            if w then
                w:write(changed)
                w:close()
                log('the Shaft radius setting became ShaftTiles (' .. tiles .. ' tile' .. (tiles == 1 and '' or 's') .. ', from your old value)')
            else
                log('mod.ini could not be written: the old Shaft radius is not converted')
            end
        end
    end
    -- the upgrade itself is WiseCore's (Scripts/shared/settings_upgrade.lua, found by NativeSharedFolder)
    local loaded, upgrade = pcall(function() return dofile(NativeSharedFolder() .. '/settings_upgrade.lua') end)
    if not loaded then log('mod.ini is not updated with this version\'s settings: ' .. tostring(upgrade)) return end
    local added, why = upgrade.apply(path, root .. '/mod.ini.default')
    if added and #added > 0 then
        log('settings added to mod.ini by this version: ' .. table.concat(added, ', '))
    elseif not added and not why:find('^no ') then
        log('mod.ini could not be updated with this version\'s settings: ' .. why)
    end
end

return M
