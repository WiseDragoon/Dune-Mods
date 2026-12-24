-- Offline test of GameTweaks/Scripts/autoloot.lua against a fake game that behaves as the real one did live on 2026-12-24:
-- opening a body rolls the player's share into the personal loot container only if CanActivateInteraction says yes (it says
-- no unless a hook answers), take all moves that container to the backpack, and taking the corpse removes the body and
-- leaves what it still carried in a bag on the ground.
-- Run from the repository root: lua5.4 GameTweaks/tests/autoloot_test.lua
local passed = 0
local function check(cond, what)
    if not cond then error('FAILED: ' .. what, 2) end
    passed = passed + 1
end

local DEATH = '/Script/DuneSandbox.DamageableActorComponent:MulticastHandleDeath'
local MAY_OPEN = '/Script/DuneSandbox.Interaction:CanActivateInteraction'
local OBJECTS = '/Game/Dune/Characters/Player/Interactions/Objects/'
local PATENT = 'BLD_Fremen_Deathstill_Patent'

-- ---- objects. Any use but IsValid of an object that is gone crashes the real game: it fails the test.
local nextAddress = 0
local function object(class, fields)
    nextAddress = nextAddress + 16
    local address, o = nextAddress, fields or {}
    o.alive = true
    function o.IsValid() return o.alive end
    function o.GetAddress() assert(o.alive, 'GetAddress on a gone object') return address end
    function o.IsA(_, path) assert(o.alive, 'IsA on a gone object') return path == '/Script/DuneSandbox.' .. class end
    return o
end
local NULL = setmetatable({}, { __index = function(_, k)
    if k == 'IsValid' then return function() return false end end
    error('null.' .. tostring(k))
end })
local function name(text) return { ToString = function() return text end } end
local function boxed(v) return { get = function() return v end } end
local function weak(v) return { Get = function() return v end } end

-- ---- the fake game ------------------------------------------------------------------------------------------------
local hooks, objects, backpack, ground, room, player, controller, window, box, bag, rows, patents, calls
function RegisterHook(path, pre, post)
    hooks[path] = { pre = pre, post = post }
    return 1, 2
end
function UnregisterHook(path) hooks[path] = nil end
function StaticFindObject(path) return objects[path] or NULL end
function FindFirstOf(class) return class == 'DunePlayerController' and controller or NULL end
function StaticConstructObject(class, outer)
    check(outer == player, 'an interaction belongs to the character')
    local act = object('Interaction')
    function act.GetTargetActor() return act.m_Target.body end
    function act.GetInstigator() return act.m_Instigator end
    function act.CanActivateInteraction() error('CanActivateInteraction on a built interaction crashes the game') end
    function act.OnCompleteInteraction()
        calls[#calls + 1] = class.name
        return class.complete(act.m_Target.body)
    end
    return act
end

local function newGame()
    hooks, objects, backpack, ground, room, rows, patents, calls, window = {}, {}, {}, {}, 100, {}, { [PATENT] = 0 }, {}, NULL
    bag = object('ItemInventory', { items = {} })
    function bag.IsInventoryEmpty() return #bag.items == 0 end
    box = object('PersonalLootContainerInventory', { m_Inventory = bag, m_CurrentLootComponent = NULL, refuse = false })
    function box.ServerSetCurrentLootComponent(_, share, at)
        assert(at.X == 0 and at.Y == 0 and at.Z == 0, 'a location')
        if share ~= nil then
            local answer = hooks[MAY_OPEN]
            if box.refuse or not (answer and answer.post() == true) then return end
        end
        if box.m_CurrentLootComponent.IsValid() then box.m_CurrentLootComponent.items = bag.items end -- what is left goes back
        box.m_CurrentLootComponent, bag.items = share or NULL, share and share.items or {}
    end
    player = object('DunePlayerCharacter', { m_PersonalLootContainerInventory = box })
    local list = setmetatable({}, { __len = function() local n = 0 for _ in pairs(patents) do n = n + 1 end return n end,
        __index = function(_, i)
            local keys = {}
            for k in pairs(patents) do keys[#keys + 1] = k end
            table.sort(keys)
            return { ItemKey = name(keys[i]), UnlockedState = patents[keys[i]] }
        end })
    player.m_TechKnowledgePlayerComponent = object('TechKnowledgePlayerComponent', { m_TechKnowledge = { m_TechKnowledgeData = list } })
    controller = object('DunePlayerController', { MyHUD = object('HUD', { GetActiveWindow = function() return window end }) })
    function controller.GetDunePlayerCharacter() return player end
    local function class(short, complete, default)
        objects[OBJECTS .. short .. '.' .. short .. '_C'] = object('Class', { name = short, complete = complete, GetCDO = function() return default end })
    end
    class('BP_TakeAllLootInNPCInteraction', function()
        while #bag.items > 0 and room > 0 do backpack[#backpack + 1] = table.remove(bag.items, 1) room = room - 1 end
        return true
    end)
    class('BP_PickupCorpseInteraction', function(body)
        if room == 0 then return false end
        backpack[#backpack + 1] = 'Corpse'
        for _, item in ipairs(body.m_PerPlayerLootComponent.items) do ground[#ground + 1] = item end
        body.alive, body.m_PerPlayerLootComponent.alive = false, false
        return true
    end, object('PickupCorpseInteraction', { m_TechTreeItemRequirement = name(PATENT) }))
    objects['/Game/Dune/AI/Config/CDT_NPCConfigs.CDT_NPCConfigs'] = object('DataTable', { FindRow = function(_, row) return rows[row] end })
end

local made = 0
local function enemy(items, row)
    made = made + 1
    row = row or 'Raider'
    rows[row] = rows[row] or { m_bCanBePickedUp = true }
    local path = '/Game/Map.Map:PersistentLevel.Enemy_' .. made
    local body = object('DuneNpcCharacter', { dead = true, m_PerPlayerLootComponent = object('Loot', { items = items }) })
    local target = object('CharacterStateInteractionComponent', { body = body })
    function body.GetFullName() return 'Enemy_C ' .. path end
    function body.IsDead() assert(body.alive, 'IsDead on a gone object') return body.dead end
    function body.GetCharacterStateInteractionComponent() return target end
    function body.GetNpcConfigDTRowName() return name(row) end
    objects[path] = body
    return body
end
local function killed(victim, by)
    hooks[DEATH].pre(boxed(object('DamageableActorComponent', { GetOwner = function() return victim end })),
        boxed({ m_Controller = weak(by) }))
end

local logs, run
local function logged(text) for _, l in ipairs(logs) do if l:find(text, 1, true) then return true end end return false end
local function start()
    newGame()
    logs = {}
    local function valid(o) return o ~= nil and o ~= false and o:IsValid() end
    run = dofile('GameTweaks/Scripts/autoloot.lua').new({ log = function(s) logs[#logs + 1] = s end, valid = valid,
        call = function(f) local ok, v = pcall(f) if ok then return v end end })
end
local OFF, LOOT, CORPSES, BOTH = {}, { lootEnemies = true }, { lootCorpses = true }, { lootEnemies = true, lootCorpses = true }
local function got() return table.concat(backpack, ' ') end

-- ---- off: no hook, and nothing is done ------------------------------------------------------------------------------
start()
check(run(OFF) == true and hooks[DEATH] == nil, 'both off: the game is not listened to')

-- ---- contents only ----------------------------------------------------------------------------------------------------
start()
run(LOOT)
check(hooks[DEATH] ~= nil, 'one on: listening')
local body = enemy({ 'Coins', 'Fiber' })
killed(body, controller)
check(got() == '', 'nothing is taken inside the death event itself')
run(LOOT)
check(got() == 'Coins Fiber' and body.alive, 'the contents are taken, the body stays')
check(hooks[MAY_OPEN] == nil, 'the answer to the game\'s question lives for the one call only')
check(box.m_CurrentLootComponent == NULL, 'the body is closed again')
check(#logs == 1 and logged('contents taken'), 'one line in the log')
run(LOOT)
check(got() == 'Coins Fiber' and #calls == 1, 'a body is looted once')

-- ---- both: contents first, then the corpse ------------------------------------------------------------------------------
start()
run(BOTH)
local first, second = enemy({ 'Coins' }), enemy({})
killed(first, controller)
killed(second, controller)
run(BOTH)
check(got() == 'Coins Corpse Corpse' and not first.alive and not second.alive and #ground == 0, 'two kills in one pass, an empty body too')

-- ---- the corpse alone: its contents stay on the ground --------------------------------------------------------------------------
start()
run(CORPSES)
body = enemy({ 'Coins' })
killed(body, controller)
run(CORPSES)
check(got() == 'Corpse' and not body.alive and table.concat(ground) == 'Coins', 'the corpse without its contents')

-- ---- what the game would not let the player take --------------------------------------------------------------------------
start()
run(BOTH)
patents[PATENT] = 1
body = enemy({ 'Coins' })
killed(body, controller)
run(BOTH)
check(got() == 'Coins' and body.alive and logged('the Deathstill is not unlocked'), 'no Deathstill: the contents only')
patents = {}
killed(enemy({ 'Fiber' }), controller)
run(BOTH)
check(got() == 'Coins Fiber', 'a patent the game does not list: not unlocked')
patents = { [PATENT] = 0 }
rows.Boss = { m_bCanBePickedUp = false }
body = enemy({ 'Key' }, 'Boss')
killed(body, controller)
run(BOTH)
check(got() == 'Coins Fiber Key' and body.alive and logged('this enemy\'s corpse cannot be taken'), 'an enemy that cannot be picked up')

-- ---- a full backpack: nothing is lost ------------------------------------------------------------------------------------
start()
run(BOTH)
room = 1
body = enemy({ 'Coins', 'Fiber' })
killed(body, controller)
run(BOTH)
check(got() == 'Coins' and body.alive and #body.m_PerPlayerLootComponent.items == 1, 'what does not fit stays in the body, and the corpse stays')
check(logged('no room for all of it'), 'said')
room = 5
run(BOTH)
check(got() == 'Coins', 'and it is left to the player')
start()
run(BOTH)
room = 2
body = enemy({ 'Coins', 'Fiber' })
killed(body, controller)
run(BOTH)
run(BOTH)
check(got() == 'Coins Fiber' and body.alive and #calls == 2 and logged('corpse left (the game refused it)'), 'a corpse the game refuses: the body stays, tried once')

-- ---- who killed what --------------------------------------------------------------------------------------------------------
start()
run(BOTH)
killed(enemy({ 'Coins' }), object('AIController'))
killed(enemy({ 'Coins' }), nil)
killed(enemy({ 'Coins' }), NULL)
killed(object('DuneVehicle'), controller)
killed(player, controller)
killed(NULL, controller)
run(BOTH)
check(got() == '' and #logs == 0, 'another killer, no killer, and what is not an enemy: nothing')

-- ---- later: a window is open, not dead yet, refused, gone ------------------------------------------------------------------
start()
run(LOOT)
window = object('Window')
body = enemy({ 'Coins' })
killed(body, controller)
run(LOOT)
check(got() == '' and #calls == 0, 'a window of the game is open: not touched')
window, body.dead = NULL, false
run(LOOT)
check(got() == '', 'not dead yet: waits')
body.dead, box.refuse = true, true
run(LOOT)
check(got() == '' and hooks[MAY_OPEN] == nil, 'the body does not open: waits, and the answer is gone')
box.refuse = false
run(LOOT)
check(got() == 'Coins', 'looted once it can be')
body = enemy({ 'Coins' })
killed(body, controller)
body.alive = false
run(LOOT)
check(got() == 'Coins' and logged('is gone'), 'a body that is gone is dropped')
local A = dofile('GameTweaks/Scripts/autoloot.lua')
box.refuse = true
killed(enemy({ 'Coins' }), controller)
for _ = 1, A.TRIES do run(LOOT) end
check(logged('could not be looted'), 'a body that never opens is given up')
box.refuse = false
run(LOOT)
check(got() == 'Coins', 'for good')

-- ---- an error on one body does not stop the next, and the body is closed ------------------------------------------------------
start()
run(LOOT)
local bad, good = enemy({ 'Coins' }), enemy({ 'Fiber' })
function bad.GetCharacterStateInteractionComponent() error('boom') end
killed(bad, controller)
killed(good, controller)
run(LOOT)
run(LOOT)
check(got() == 'Fiber' and #logs == 2 and logged('boom'), 'the error is told once, the other body is looted')
check(box.m_CurrentLootComponent == NULL and #bad.m_PerPlayerLootComponent.items == 1, 'the bad one is closed with its contents')

-- ---- turned off while playing ----------------------------------------------------------------------------------------------
run(OFF)
killed(enemy({ 'Coins' }), controller)
run(LOOT)
check(got() == 'Fiber', 'a kill made while it is off is not looted later')

print(passed .. ' checks passed')
