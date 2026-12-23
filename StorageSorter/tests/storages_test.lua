-- Offline test of how game.lua reads the names of a base's storages (G.storages, G.depositFacts), with fake placed pieces and a fake
-- item table: the special chests by their names in the game's language. Run from the repository root:
--   lua5.4 StorageSorter/tests/storages_test.lua
NativeSharedFolder = function() return 'shared' end
local lists, plan = dofile('StorageSorter/Scripts/lists.lua'), dofile('StorageSorter/Scripts/plan.lua')
local passed = 0
local function check(cond, what)
    if not cond then error('FAILED: ' .. what, 2) end
    passed = passed + 1
end

local function text(s) return { ToString = function() return s end } end
local function object(path, fields)
    fields = fields or {}
    fields.IsValid = function() return true end
    fields.GetFullName = function() return 'Object ' .. path end
    fields.GetPathName = function() return path end
    return fields
end

-- The base with a chest of each name, read in a game whose items have these names: { [name in Manage] = the storage's record }.
local function read(items, chests, withLists)
    local rows = object('/Game/Items.Items', { RowStruct = { GetFName = function() return text('BaseItemTableRow') end } })
    function rows:ForEachRow(f)
        for i, n in ipairs(items) do f('Item' .. i, { StaticData = { Name = text(n), ShortDesc = text('') } }) end
    end
    local pieces, facts = {}, {}
    local G
    for i, n in ipairs(chests) do
        local inv = object('/Inventory' .. i, { m_InitialMaxItemCount = 45, m_MaxItemVolume = 1000 })
        pieces[i] = object('/Piece' .. i, { m_BuildingType = { Name = text('MediumStorageContainer_Placeable') }, m_bIsHologram = false,
            m_TotemOwnerEntityId = { m_Id = 7 }, m_PlaceableDisplayCustomName = text(n),
            m_ContainerInventoryComponent = object('/Component' .. i, { m_Inventory = inv }) })
    end
    FindAllOf = function(class) return class == 'DataTable' and { rows } or class == 'DunePlaceableBase' and pieces or nil end
    StaticFindObject = function(path) return path == '/Game/Items.Items' and rows or nil end
    G = dofile('StorageSorter/Scripts/game.lua')
    local found = {}
    for _, s in ipairs((G.storages(7, withLists))) do found[chests[tonumber(s.id:match('%d+$'))]] = s end
    for i, n in ipairs(chests) do facts[n] = G.depositFacts(pieces[i]) end
    return found, facts
end

local RUSSIAN = { 'Железный слиток', 'Медный слиток', 'Железная руда', 'Чернильные ботинки' }
local ENGLISH = { 'Iron Ingot', 'Copper Ingot', 'Iron Ore' }
local NAMES = { 'Свалка', 'Чёрный список', 'Мусор', 'Список мусора', 'Dump', 'Blacklist', 'Trash', 'слиток', 'Разное', 'Мусор Ивана',
    'Средний контейнер для хранения', '##MediumStorageContainer_Placeable' }

local s, facts = read(RUSSIAN, NAMES, true)
check(s['Свалка'].name == 'Dump' and plan.isDump(s['Свалка']) and s['Свалка'].own, 'Russian: a Dump, which nothing picks as a place to put things')
check(s['Свалка'].label == '"Свалка"', 'the log keeps the player\'s own word')
check(plan.isDump(facts['Свалка']) and plan.isDump(facts['Dump']) and not plan.isDump(facts['слиток']), 'Quick Deposit knows the Dump too')
check(s['Чёрный список'].list == lists.BLACK and s['Мусор'].list == lists.TRASH and s['Список мусора'].list == lists.TRASH, 'Russian lists')
check(s['Blacklist'].list == lists.BLACK and s['Trash'].list == lists.TRASH and plan.isDump(s['Dump']), 'the English names too')
check(s['слиток'].name == 'слиток' and not s['слиток'].own and not s['слиток'].list, 'an item\'s chest')
check(s['Разное'].own and s['Мусор Ивана'].own and not s['Мусор Ивана'].list, 'the player\'s own names')
check(s['Средний контейнер для хранения'].name == '' and s['##MediumStorageContainer_Placeable'].name == '', 'never renamed')
s = read(RUSSIAN, NAMES)
check(not (s['Чёрный список'] or s['Мусор'] or s['Список мусора'] or s['Trash']) and s['Свалка'] and s['слиток'], 'the list chests are no storages')

s, facts = read(ENGLISH, NAMES, true)
check(s['Мусор'].own and not s['Мусор'].list and s['Свалка'].own and not plan.isDump(s['Свалка']), 'in an English game they are the player\'s own names')
check(s['Trash'].list == lists.TRASH and s['Blacklist'].list == lists.BLACK and plan.isDump(s['Dump']) and plan.isDump(facts['Dump']), 'and the English ones work')

print(string.format('storages_test: %d checks passed', passed))
