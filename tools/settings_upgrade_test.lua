-- Offline checks for shared/settings_upgrade.lua, and that every mod's copy is the canonical one.
--   lua5.4 tools/settings_upgrade_test.lua      (from the repo root)
local U = dofile('shared/settings_upgrade.lua')
local passed, failed = 0, 0
local function check(name, cond)
    if cond then passed = passed + 1 else failed = failed + 1; print('FAIL ' .. name) end
end

-- The user's file after updating Storage Sorter to 1.1.0 (2026-12-06): an old one, one key without its notes, their values.
local user = [[
[StorageSorter]

; @label Sort
; @type boolean
Enabled=false

; @label Log moves
; @type boolean
LogMoves=false

CraftFromAllBases=false
OldKey=7
]]
local default = [[
[StorageSorter]

; @label Sort
; @description Sorts.
; @type boolean
; @default true
Enabled=true

; @label Log moves
; @type boolean
LogMoves=true

; @label Craft with every base's storage
; @type boolean
CraftFromAllBases=true

; @label Refill generators
; @type boolean
RefillGenerators=true
]]
local text, added = U.merge(user, default)
check('the user\'s values stay', text:find('\nEnabled=false\n', 1, true) and text:find('\nLogMoves=false\n', 1, true)
    and text:find('\nCraftFromAllBases=false\n', 1, true))
check('a new key comes with its default', text:find('\nRefillGenerators=true\n', 1, true))
check('and its notes', text:find('; @label Refill generators\n; @type boolean\nRefillGenerators=true', 1, true))
check('a key that lost its notes gets them back', text:find("; @label Craft with every base's storage\n; @type boolean\nCraftFromAllBases=false", 1, true))
check('the new version\'s notes', text:find('; @description Sorts.', 1, true))
check('a key only the user has is kept', text:find('\nOldKey=7\n', 1, true))
check('added: just the new one', #added == 1 and added[1] == 'RefillGenerators')
check('nothing doubled', select(2, text:gsub('Enabled=', '')) == 1 and select(2, text:gsub('CraftFromAllBases=', '')) == 1)
local again = U.merge(text, default)
check('merging again changes nothing', again == text)
check('no user file: the default', (U.merge('', default)) == default)
check('CRLF user file is read', (U.merge(user:gsub('\n', '\r\n'), default)) == text)
do -- another section of the user's is kept
    local t = U.merge('[A]\nx=1\n[Mine]\ny=2\n', '[A]\nx=0\nz=3\n')
    check('the default\'s section, the user\'s value, the new key', t:find('[A]\nx=1\nz=3\n', 1, true) ~= nil)
    check('the user\'s own section at the end', t:find('[Mine]\ny=2\n', 1, true) ~= nil)
end
do -- apply: writes the file, then leaves it alone
    local dir = os.getenv('TMPDIR') or '/tmp'
    local ini, def = dir .. '/su_test_mod.ini', dir .. '/su_test_mod.ini.default'
    local f = io.open(ini, 'w') f:write(user) f:close()
    f = io.open(def, 'w') f:write(default) f:close()
    local a = U.apply(ini, def)
    f = io.open(ini, 'r') local written = f:read('a') f:close()
    check('apply writes the merged file', written == text and #a == 1)
    check('apply again: nothing new', #U.apply(ini, def) == 0)
    os.remove(ini) os.remove(def)
    local none, why = U.apply(ini, def)
    check('no default file: nil and why', none == nil and why)
end
-- every mod's copy is the canonical one
local canon = io.open('shared/settings_upgrade.lua'):read('a')
for _, mod in ipairs({ 'StorageSorter', 'MorePlots', 'GameTweaks', 'Portals' }) do -- (the Elevator reads WiseCore's copy, by NativeSharedFolder)
    local f = io.open(mod .. '/Scripts/settings_upgrade.lua')
    check(mod .. ' ships the canonical copy', f and f:read('a') == canon)
end
print(string.format('settings_upgrade: %d passed, %d failed', passed, failed))
if failed > 0 then os.exit(1) end
