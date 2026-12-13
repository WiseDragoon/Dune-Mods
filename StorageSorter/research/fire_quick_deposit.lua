-- Research probe (DevBridge), 2026-12-10: fires the game's own PlaceableActionStorageQuickDeposit at a storage that is NOT the
-- one the player looks at, to learn whether the action is range-gated, and what it takes from where. WRITES: the action
-- moves the player's matching items into that storage (what F does at a chest).
--   tools/bridge.sh StorageSorter/research/fire_quick_deposit.lua      1st run: snapshot, fire (S.qd = the snapshot)
--   tools/bridge.sh StorageSorter/research/fire_quick_deposit.lua      2nd run (a second later): report the difference
-- Header: LABEL = a part of the storage's label to fire at (the first storage with that label holding something the
-- backpack holds, the farthest first when FAR).
local LABEL, FAR = 'Ammunition', false
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local game = dofile(ROOT .. 'game.lua')
if not game.init(N) then return 'init failed' end
local pc, pawn = game.player()
if not (pc and pawn) then return 'no player' end
local mine = pawn:GetFName():ToString()
local here = pawn:K2_GetActorLocation()

local function inventory(name)
    for _, i in ipairs(FindAllOf('ItemInventory') or {}) do
        if valid(i) then
            local full = i:GetFullName()
            if full:find(mine, 1, true) and full:sub(-#name * 2 - 8) == '.' .. name .. '.' .. name .. '_Inner' then return i end
        end
    end
end
local PLAYER = { 'BackpackInventory', 'RadialMenuShortcutInventory', 'EquipmentInventory' }
local function totals(inv)
    local t = {}
    for _, it in ipairs(inv and game.items(pawn, inv) or {}) do t[it.template] = (t[it.template] or 0) + it.count end
    return t
end
local function snapshot(target)
    local snap = { player = {}, target = totals(target.inv) }
    for _, name in ipairs(PLAYER) do snap.player[name] = totals(inventory(name)) end
    return snap
end
local function name(t) return pcall(game.itemName, t) and tostring(game.itemName(t)) or t end

if S.qd and S.qd.fired then
    local qd = S.qd
    S.qd = nil
    local target
    for _, s in ipairs(game.everyStorage(pawn)) do if s.key == qd.key then target = s end end
    if not target then return 'the target storage is gone' end
    local after = snapshot(target)
    local out = { string.format('fired at %s (%.1f m); difference after %.1f s:', qd.label, qd.dist, os.clock() - qd.at) }
    local function diff(title, a, b)
        local keys = {}
        for t in pairs(a) do keys[t] = true end
        for t in pairs(b) do keys[t] = true end
        for t in pairs(keys) do
            if (a[t] or 0) ~= (b[t] or 0) then out[#out + 1] = string.format('  %s: %s %d -> %d', title, name(t), a[t] or 0, b[t] or 0) end
        end
    end
    for _, n in ipairs(PLAYER) do diff(n, qd.before.player[n], after.player[n]) end
    diff('target', qd.before.target, after.target)
    if #out == 1 then out[2] = '  NOTHING changed' end
    return table.concat(out, '\n')
end

-- pick the target: a storage whose label has LABEL and that holds something the backpack holds
local backpack = totals(inventory('BackpackInventory'))
local best
for _, s in ipairs(game.everyStorage(pawn)) do
    if (s.label or ''):find(LABEL, 1, true) then
        local comp = s.inv:GetOuter()
        local actor = valid(comp) and comp:GetOwner()
        local match = false
        for _, it in ipairs(s.items or {}) do if backpack[it.template] then match = true end end
        if valid(actor) and match then
            local l = actor:K2_GetActorLocation()
            local d = math.sqrt((l.X - here.X) ^ 2 + (l.Y - here.Y) ^ 2 + (l.Z - here.Z) ^ 2) / 100
            if not best or (FAR and d > best.dist) or (not FAR and d < best.dist) then best = { s = s, actor = actor, dist = d } end
        end
    end
end
if not best then return 'no storage labelled ' .. LABEL .. ' holds anything the backpack holds' end

local ctx, why = game.context(pc, pawn)
if not ctx then return 'no context: ' .. tostring(why) end
local cls = StaticFindObject('/Script/DuneSandbox.PlaceableActionStorageQuickDeposit')
if not valid(cls) then return 'action class not found' end
local act = StaticConstructObject(cls, ctx.handler)
if not valid(act) then return 'action not created' end
act.m_Instigator = pc
act.m_Placeable = best.actor
S.qd = { fired = true, key = best.s.key, label = best.s.label, dist = best.dist, before = snapshot(best.s), at = os.clock() }
ctx.handler:ServerPerformAction({ m_ActionMessage = act })
return string.format('fired PlaceableActionStorageQuickDeposit at %s, %.1f m away; run again to report', best.s.label, best.dist)
