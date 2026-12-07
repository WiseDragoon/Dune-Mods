-- Settings upgrade 1.0 (dune-mods; ours, free to copy and change). The canonical copy is shared/settings_upgrade.lua;
-- mods ship it unchanged in Scripts/ (tools/settings_upgrade_test.lua tests it).
--
-- Launchers keep a mod.ini the user changed when they update the mod (the Linux Dune Launcher keeps the whole file:
-- ModFiles.PreserveData), so a new version's new settings never reach it, and the settings menus (the launcher's gear,
-- NBS Settings, Mod Settings) list only what the file has, with its `; @` notes (Storage Sorter 1.1.0, 2026-12-06: none
-- of its four new settings showed; the user's file even had CraftFromAllBases without its notes). So each package also
-- ships its settings file untouched as mod.ini.default (not a settings file to a launcher: always replaced), and at
-- start the mod rebuilds mod.ini from it: the new version's sections, notes and order, with every value the user had.
-- Keys the user has that the version doesn't are kept at the end of their section.
--
--   local upgrade = dofile(ROOT .. '/Scripts/settings_upgrade.lua')
--   local added = upgrade.apply(ROOT .. '/mod.ini', ROOT .. '/mod.ini.default') -- nil, or the keys new to the user
local M = { VERSION = '1.0' }

local function read(path)
    local f = io.open(path, 'rb')
    if not f then return nil end
    local text = f:read('a')
    f:close()
    return text
end

local function lines(text)
    local list = {}
    for line in (text:gsub('\r\n', '\n') .. (text:sub(-1) == '\n' and '' or '\n')):gmatch('(.-)\n') do list[#list + 1] = line end
    return list
end

local function key(line)
    if line:match('^%s*[;#]') then return nil end
    return line:match('^%s*([^=%[%s][^=]-)%s*=')
end

-- { [section] = { order = { key... }, values = { [key] = value line } } } and the sections in order.
local function values(text)
    local out, sections, section = {}, {}, ''
    for _, line in ipairs(lines(text)) do
        local name = line:match('^%s*%[(.-)%]%s*$')
        if name then
            section = name
        else
            local k = key(line)
            if k then
                if not out[section] then out[section] = { order = {}, lines = {} } sections[#sections + 1] = section end
                if not out[section].lines[k] then out[section].order[#out[section].order + 1] = k end
                out[section].lines[k] = line:match('^%s*(.-)%s*$')
            end
        end
    end
    return out, sections
end

-- The new mod.ini text: `default` with the user's value lines (`user`) put in for its keys, and the user's other keys
-- at the end of their section (sections the default lacks at the end). Also the keys the user didn't have.
function M.merge(user, default)
    local mine = values(user)
    local theirs = values(default)
    local out, added, used, section = {}, {}, {}, ''
    local function rest(name)
        local m = mine[name]
        if not m then return end
        for _, k in ipairs(m.order) do
            if not (theirs[name] and theirs[name].lines[k]) and not used[name .. '\n' .. k] then
                used[name .. '\n' .. k] = true
                out[#out + 1] = m.lines[k]
            end
        end
    end
    local seen = {}
    for _, line in ipairs(lines(default)) do
        local name = line:match('^%s*%[(.-)%]%s*$')
        if name then
            rest(section)
            section = name
            seen[name] = true
            out[#out + 1] = line
        else
            local k = key(line)
            if k then
                local m = mine[section] and mine[section].lines[k]
                if m then out[#out + 1] = m else out[#out + 1] = line added[#added + 1] = k end
            else
                out[#out + 1] = line
            end
        end
    end
    rest(section)
    local _, order = values(user)
    for _, name in ipairs(order) do
        if not seen[name] and name ~= '' then
            out[#out + 1] = ''
            out[#out + 1] = '[' .. name .. ']'
            rest(name)
        end
    end
    return table.concat(out, '\n') .. '\n', added
end

-- Rebuilds iniPath from defaultPath (above), when that changes it. Returns the keys added (a list, maybe empty), or nil
-- and why (no default file: a mod run from its source folder; or the file couldn't be written).
function M.apply(iniPath, defaultPath)
    local default = read(defaultPath)
    if not default then return nil, 'no ' .. defaultPath end
    local user = read(iniPath) or ''
    local text, added = M.merge(user, default)
    if text == user then return added end
    local tmp = iniPath .. '.tmp'
    local f = io.open(tmp, 'wb')
    if not f then return nil, 'could not write ' .. tmp end
    f:write(text)
    f:close()
    os.remove(iniPath) -- rename doesn't replace a file on Windows
    if not os.rename(tmp, iniPath) then return nil, 'could not replace ' .. iniPath end
    return added
end

return M
