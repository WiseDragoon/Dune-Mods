-- Tests for Scripts/settings.lua: the old Shaft radius (cm) becomes ShaftTiles before the new version's settings are merged into the
-- user's mod.ini (the merge takes a user's value only for keys the file has, so the conversion has to come first). Pure Lua 5.4:
--   lua5.4 Elevator/tests/settings_test.lua       (from the repository root)
local here = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/[^/]+$') or '.'
local SHARED = here .. '/../../shared'
NativeSharedFolder = function() return SHARED end -- WiseCore's shared files are the repository's shared/ folder here
local settings = dofile(here .. '/../Scripts/settings.lua')
local floors = dofile(here .. '/../Scripts/floors.lua')
local upgrade = dofile(SHARED .. '/settings_upgrade.lua')

local passed = 0
local function check(cond, what)
    if not cond then error('FAILED: ' .. what, 2) end
    passed = passed + 1
end
local function read(path) local f = assert(io.open(path, 'rb')) local t = f:read('a') f:close() return t end
local function tiles(cm) return floors.shaftTiles(cm, 512) end

-- the text step
local old = '[Elevator]\n\n; @label Shaft radius (cm)\nShaftRadius=1500\n\nFloorGap=300\n'
local out, n = settings.addShaftTiles(old, tiles)
check(n == 2 and out == '[Elevator]\n\n; @label Shaft radius (cm)\nShaftRadius=1500\nShaftTiles=2\n\nFloorGap=300\n', 'a ShaftTiles line is added after the old key (1500 cm: 2 tiles)')
check(settings.addShaftTiles('[Elevator]\nShaftRadius=800\nShaftTiles=3\n', tiles) == nil, 'a file that has ShaftTiles already is left alone')
check(settings.addShaftTiles('[Elevator]\nFloorGap=300\n', tiles) == nil, 'a file without the old key too')
check(settings.addShaftTiles('[Elevator]\n; ShaftRadius=1500\n', tiles) == nil, 'a commented old key is not one')
check(select(2, settings.addShaftTiles('[Elevator]\r\nShaftRadius=800\r\n', tiles)) == 1, 'CRLF files work')

-- through the real merge, with the repository's own mod.ini as the package's mod.ini.default
local default = read(here .. '/../mod.ini')
local converted = settings.addShaftTiles(old, tiles)
local merged = upgrade.merge(converted, default)
check(merged:match('\nShaftTiles=2\n') ~= nil, 'the user\'s 1500 cm comes out as ShaftTiles=2 after the upgrade')
check(merged:match('\nFloorGap=300\n') ~= nil, 'their other values are kept')
check(merged:match('; @label Shaft reach %(tiles%)') ~= nil and merged:match('\nDoors=true\n') ~= nil, 'the new version\'s notes and the new Doors setting come in')
check(merged:find('ShaftRadius=1500', 1, true) ~= nil and merged:find('ShaftRadius', 1, true) > merged:find('Fade=', 1, true), 'the old key is left unused at the end of its section')
-- without the conversion the user's value would be lost: this is why the order matters
local lost = upgrade.merge(old, default)
check(lost:match('\nShaftTiles=1\n') ~= nil, 'a merge alone gives the default 1 (the old value would be lost)')

-- the file step, and again: the second start finds nothing to do
local dir = os.tmpname()
os.remove(dir)
os.execute('mkdir -p "' .. dir .. '/Scripts"')
local function write(path, text) local f = assert(io.open(path, 'wb')) f:write(text) f:close() end
write(dir .. '/mod.ini', old)
write(dir .. '/mod.ini.default', default)
local logs = {}
settings.start(dir, tiles, function(text) logs[#logs + 1] = text end)
local after = read(dir .. '/mod.ini')
check(after:match('\nShaftTiles=2\n') and after:match('Doors=true') and after:match('\nShaftRadius=1500\n'), 'start: mod.ini has the tiles, the new setting and the old key')
check(#logs == 2 and logs[1]:find('ShaftTiles %(2 tiles') and logs[2]:find('Doors'), 'start: says what it did')
logs = {}
settings.start(dir, tiles, function(text) logs[#logs + 1] = text end)
check(#logs == 0 and read(dir .. '/mod.ini') == after, 'the next start changes nothing and says nothing')
-- a user who never changed it: the default stays 1
write(dir .. '/mod.ini', '[Elevator]\nShaftRadius=800\nFloorGap=200\n')
settings.start(dir, tiles, function() end)
check(read(dir .. '/mod.ini'):match('\nShaftTiles=1\n') ~= nil, '800 cm: 1 tile')
os.execute('rm -rf "' .. dir .. '"')

print('settings_test: ' .. passed .. ' checks passed')
return passed
