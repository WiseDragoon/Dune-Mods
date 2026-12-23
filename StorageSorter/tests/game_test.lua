-- Offline checks for game.lua's merge-or-move and partial-move steps (G.mergeOrMove, G.splitMove), with a fake world:
-- inventories as lists of stacks, and operations that can be told to fail. These steps move the player's items,
-- through an inventory of theirs (the trading inventory; "backpack" here).
--   lua5.4 StorageSorter/tests/game_test.lua      (from the repo root)
local here = arg[0]:match('^(.*)/tests/') or 'StorageSorter'
NativeSharedFolder = function() return 'shared' end -- WiseCore's shared Lua files are the repository's shared/ folder here
local G = dofile(here .. '/Scripts/game.lua')
local passed, failed = 0, 0
local out = io.write
local function check(name, cond)
    if cond then passed = passed + 1 else failed = failed + 1; out('FAIL ' .. name .. '\n') end
end

-- A world: inventories by name, each { stacks = { [id] = { template, count } } }; ops record what they did.
local function world(spec, fail)
    local w = { inv = {}, log = {}, fail = fail or {} }
    for name, stacks in pairs(spec) do
        w.inv[name] = { name = name, stacks = {}, slots = stacks.slots or 45 }
        for id, s in pairs(stacks) do
            if type(id) == 'string' and id ~= 'slots' then w.inv[name].stacks[id] = { template = s[1], count = s[2] } end
        end
    end
    local function where(id) for _, inv in pairs(w.inv) do if inv.stacks[id] then return inv end end end
    local step = 0
    w.ops = {
        items = function(inv)
            local list = {}
            for id, s in pairs(inv.stacks) do list[#list + 1] = { id = id, template = s.template, count = s.count } end
            table.sort(list, function(a, b) return a.id < b.id end)
            return list
        end,
        stack = function() return 1000 end,
        move = function(id, inv)
            step = step + 1
            w.log[#w.log + 1] = 'move ' .. id .. ' > ' .. inv.name
            if w.fail[step] then return false end
            local from = where(id)
            inv.stacks[id], from.stacks[id] = from.stacks[id], nil
            return true
        end,
        join = function(inv, src, dst, n)
            step = step + 1
            w.log[#w.log + 1] = string.format('join %s > %s x%d in %s', src, dst, n, inv.name)
            if w.fail[step] then return false end
            inv.stacks[dst].count = inv.stacks[dst].count + n
            inv.stacks[src] = nil
            return true
        end,
        split = function(inv, id, n)
            step = step + 1
            w.log[#w.log + 1] = string.format('split %s x%d in %s', id, n, inv.name)
            if w.fail[step] or not inv.stacks[id] then return nil end
            local s = inv.stacks[id]
            s.count = s.count - n
            inv.stacks[id .. "'"] = { template = s.template, count = n }
            return id .. "'"
        end,
        freeSlots = function(inv) local n = 0 for _ in pairs(inv.stacks) do n = n + 1 end return inv.slots - n end,
    }
    w.ops.staging = w.inv.backpack
    w.ops.stagingLabel = 'your backpack'
    return w
end
local function run(w, id, template, count, to) return G.mergeOrMove(w.ops, id, template, count, w.inv[to]) end
local function trail(w) return table.concat(w.log, '; ') end

-- no stack of the item in the target: a plain move
local w = world({ out = { S = { 'Oil', 100 } }, box = {}, backpack = {} })
local ok, how = run(w, 'S', 'Oil', 100, 'box')
check('plain move', ok and how == 'moved' and w.inv.box.stacks.S and trail(w) == 'move S > box')

-- a stack of the item in the target: merged through the backpack, in four steps
w = world({ out = { S = { 'Oil', 100 } }, box = { E = { 'Oil', 500 } }, backpack = {} })
ok, how = run(w, 'S', 'Oil', 100, 'box')
check('merged', ok and how == 'merged' and w.inv.box.stacks.E.count == 600 and not w.inv.box.stacks.S)
check('merge order', trail(w) == 'move E > backpack; move S > backpack; join S > E x100 in backpack; move E > box')
check('backpack left as it was', next(w.inv.backpack.stacks) == nil and next(w.inv.out.stacks) == nil)

-- the target's stack would go over the most per slot: a plain move beside it
w = world({ out = { S = { 'Oil', 600 } }, box = { E = { 'Oil', 500 } }, backpack = {} })
ok, how = run(w, 'S', 'Oil', 600, 'box')
check('full stack: plain move', ok and how == 'moved' and w.inv.box.stacks.S and w.inv.box.stacks.E.count == 500)

-- another item's stack in the target does not count
w = world({ out = { S = { 'Oil', 10 } }, box = { E = { 'Stone', 5 } }, backpack = {} })
ok, how = run(w, 'S', 'Oil', 10, 'box')
check('other item: plain move', ok and how == 'moved' and trail(w) == 'move S > box')

-- fewer than two free backpack slots: a plain move
w = world({ out = { S = { 'Oil', 10 } }, box = { E = { 'Oil', 5 } }, backpack = { slots = 1 } })
ok, how = run(w, 'S', 'Oil', 10, 'box')
check('full staging inventory: plain move', ok and how:find('free slots') and w.inv.box.stacks.S and w.inv.box.stacks.E.count == 5)

-- step 1 fails (target stack into the backpack): nothing moved yet, so a plain move
w = world({ out = { S = { 'Oil', 10 } }, box = { E = { 'Oil', 5 } }, backpack = {} }, { [1] = true })
ok, how = run(w, 'S', 'Oil', 10, 'box')
check('step 1 fails', ok and how:find('could not merge') and w.inv.box.stacks.E and w.inv.box.stacks.S
    and next(w.inv.backpack.stacks) == nil)

-- step 2 fails (incoming stack into the backpack): the target stack goes back, then a plain move
w = world({ out = { S = { 'Oil', 10 } }, box = { E = { 'Oil', 5 } }, backpack = {} }, { [2] = true })
ok, how = run(w, 'S', 'Oil', 10, 'box')
check('step 2 fails', ok and w.inv.box.stacks.E and w.inv.box.stacks.S and next(w.inv.backpack.stacks) == nil)
check('step 2 order', trail(w) == 'move E > backpack; move S > backpack; move E > box; move S > box')

-- the join is refused: both stacks go to the target, side by side
w = world({ out = { S = { 'Oil', 10 } }, box = { E = { 'Oil', 5 } }, backpack = {} }, { [3] = true })
ok, how = run(w, 'S', 'Oil', 10, 'box')
check('join refused', ok and how:find('refused') and w.inv.box.stacks.E.count == 5 and w.inv.box.stacks.S.count == 10
    and next(w.inv.backpack.stacks) == nil)

-- the last step fails: reported, and the merged stack is in the backpack (not lost)
w = world({ out = { S = { 'Oil', 10 } }, box = { E = { 'Oil', 5 } }, backpack = {} }, { [4] = true })
ok, how = run(w, 'S', 'Oil', 10, 'box')
check('last step fails', not ok and how:find('backpack') and w.inv.backpack.stacks.E.count == 15)

-- no backpack known: a plain move
w = world({ out = { S = { 'Oil', 10 } }, box = { E = { 'Oil', 5 } }, backpack = {} })
w.ops.staging = nil
ok, how = run(w, 'S', 'Oil', 10, 'box')
check('no backpack: plain move', ok and w.inv.box.stacks.S and w.inv.box.stacks.E.count == 5)

-- ---- two stacks of one item in one storage (mergeOnly) -------------------------------------------------------------
w = world({ box = { E = { 'Oil', 500 }, S = { 'Oil', 6 } }, backpack = {} })
ok, how = G.mergeOrMove(w.ops, 'S', 'Oil', 6, w.inv.box, true)
check('merged in place', ok and how == 'merged' and w.inv.box.stacks.E.count == 506 and not w.inv.box.stacks.S
    and next(w.inv.backpack.stacks) == nil)
check('in-place order', trail(w) == 'move E > backpack; move S > backpack; join S > E x6 in backpack; move E > box')
w = world({ box = { S = { 'Oil', 6 }, T = { 'Stone', 5 } }, backpack = {} })
ok, how = G.mergeOrMove(w.ops, 'S', 'Oil', 6, w.inv.box, true)
check('nothing to merge onto: nothing done (no move into where it is)', not ok and how:find('not merged') and #w.log == 0)
w = world({ box = { E = { 'Oil', 500 }, S = { 'Oil', 6 } }, backpack = { slots = 1 } })
ok, how = G.mergeOrMove(w.ops, 'S', 'Oil', 6, w.inv.box, true)
check('no room to merge in: nothing done', not ok and #w.log == 0)

-- ---- part of a stack (G.splitMove): split in the backpack, the rest back where it was ----------------------------
local function part(w, id, template, count, from, to)
    return G.splitMove(w.ops, id, template, count, from and w.inv[from] or false, w.inv[to])
end
w = world({ out = { S = { 'Oil', 100 } }, box = {}, backpack = {} })
ok, how = part(w, 'S', 'Oil', 30, 'out', 'box')
check('part into an empty storage', ok and how == 'split and moved' and w.inv.out.stacks.S.count == 70
    and w.inv.box.stacks["S'"].count == 30 and next(w.inv.backpack.stacks) == nil)
check('part order', trail(w) == "move S > backpack; split S x30 in backpack; move S > out; move S' > box")

w = world({ out = { S = { 'Oil', 100 } }, box = { E = { 'Oil', 500 } }, backpack = {} })
ok, how = part(w, 'S', 'Oil', 30, 'out', 'box')
check('part merged onto the storage\'s stack', ok and how == 'split and merged' and w.inv.box.stacks.E.count == 530
    and w.inv.out.stacks.S.count == 70 and next(w.inv.backpack.stacks) == nil)
check('part merge order', trail(w) == "move S > backpack; split S x30 in backpack; move S > out; move E > backpack; "
    .. "join S' > E x30 in backpack; move E > box")

w = world({ box = {}, backpack = { S = { 'Oil', 100 } } })
ok, how = part(w, 'S', 'Oil', 40, nil, 'box')
check('a stack already in the backpack (left over) is split there, the rest stays',
    ok and w.inv.box.stacks["S'"].count == 40 and w.inv.backpack.stacks.S.count == 60 and trail(w) == "split S x40 in backpack; move S' > box")

w = world({ out = { S = { 'Oil', 100 } }, box = {}, backpack = {} }, { [2] = true })
ok, how = part(w, 'S', 'Oil', 30, 'out', 'box')
check('split refused: the stack goes back, nothing moved', not ok and how:find('refused') and w.inv.out.stacks.S.count == 100
    and next(w.inv.box.stacks) == nil and next(w.inv.backpack.stacks) == nil)

w = world({ out = { S = { 'Oil', 100 } }, box = {}, backpack = {} }, { [4] = true })
ok, how = part(w, 'S', 'Oil', 30, 'out', 'box')
check('the part could not go: it waits in the backpack (sorted next round)', not ok and how:find('part stayed')
    and w.inv.backpack.stacks["S'"].count == 30 and w.inv.out.stacks.S.count == 70)

w = world({ out = { S = { 'Oil', 100 } }, box = {}, backpack = { slots = 1 } })
ok, how = part(w, 'S', 'Oil', 30, 'out', 'box')
check('no room to split: nothing moved', not ok and how:find('free slots') and w.inv.out.stacks.S.count == 100 and #w.log == 0)

w = world({ out = { S = { 'Oil', 100 } }, box = { E = { 'Oil', 500 } }, backpack = {} }, { [5] = true })
ok, how = part(w, 'S', 'Oil', 30, 'out', 'box')
check('the merge refused: the storage\'s stack goes back, the part beside it', ok and how:find('not merged')
    and w.inv.box.stacks.E.count == 500 and w.inv.box.stacks["S'"].count == 30 and next(w.inv.backpack.stacks) == nil)

-- ---- which actors are sorters and bins (WiseCore pieces: the Small Storage Container's class, our rows) -------------
do
    local function obj(t)
        t.IsValid = function() return true end
        t.GetFullName = function(self) return 'X ' .. self.path end
        return t
    end
    local function container(row, o)
        o = o or {}
        local inv = obj({ path = '/Inv/' .. o.id })
        return obj({ path = '/Actor/' .. o.id, m_BuildingType = { Name = { ToString = function() return row end } },
            m_bIsHologram = o.hologram or false, bHidden = o.hidden or false,
            m_TotemOwnerEntityId = { m_Id = o.totem or 7 }, EntityId = { m_Id = o.entity or 0 },
            m_ContainerInventoryComponent = obj({ path = '/Comp/' .. o.id, m_Inventory = inv }),
            m_PlaceableDisplayCustomName = { ToString = function() return '##' .. row end }, m_PlayersInteracting = 0,
            GetClass = function() return { GetFName = function() return { ToString = function() return 'BP_SpiceSiloContainer_C' end } end } end })
    end
    local all = {
        container('WC_StorageSorter', { id = 1 }),
        container('WC_TrashBin', { id = 2 }),
        container('SpiceSilo_Placeable', { id = 3 }),          -- one of the game's Small Storage Containers
        container('WC_ATM', { id = 4 }),                        -- another mod's WiseCore piece on the same class
        container('WC_StorageSorter', { id = 5, hologram = true }), -- the build preview
        container('WC_TrashBin', { id = 6, totem = 0 }),        -- the game's hidden copy (no base, no entity)
    }
    FindAllOf = function(class) if class == 'BP_SpiceSiloContainer_C' then return all end end
    local sorters, bins = G.sorters(), G.bins()
    check('one sorter: our row only (not the game\'s container, the ATM, the preview)', #sorters == 1 and sorters[1].actor == all[1])
    check('one bin: our row only (not the sorter, the game\'s container, the ATM, the hidden copy)', #bins == 1 and bins[1].actor == all[2] and bins[1].label == 'Trash Bin')
    check('isSorter: class and row', G.isSorter(all[1]) and G.isSorter(all[5]) and not G.isSorter(all[3]) and not G.isSorter(all[2]))
    check('the sorter\'s own storage is an output (emptied) under its WiseCore row', G.OUTPUT_ROWS.WC_StorageSorter == 'Storage Sorter')
    check('a game Small Storage Container is still a storage', G.STORAGE_ROWS.SpiceSilo_Placeable ~= nil)
end

-- ---- vehicles: which pawns are vehicles, their seats, a base's area, a parked vehicle's cargo -----------------------
do
    local function obj(t)
        t.IsValid = t.IsValid or function() return true end
        t.GetFullName = function(self) return 'X ' .. self.path end
        return t
    end
    local PLACEHOLDER = { IsValid = function() return false end } -- a field a pawn doesn't have (an NPC's cargo)
    local cargo = obj({ path = '/World/Buggy_1.Inventory.Inventory_Inner', m_InitialMaxItemCount = 35 })
    local function pawn(name, cls, o)
        o = o or {}
        return obj({ path = '/World/' .. name, EntityId = { m_Id = o.id or 0 }, bHidden = false,
            m_VehicleInventoryComponent = o.comp or PLACEHOLDER,
            K2_GetActorLocation = function() return { X = o.x or 0, Y = o.y or 0, Z = 0 } end,
            GetSeatedCharacters = function() return o.seated or {} end,
            GetAttachParentActor = function() return o.parent end,
            GetClass = function() return { GetFName = function() return { ToString = function() return cls end } end } end })
    end
    local buggy = pawn('Buggy_1', 'BP_Buggy_CHOAM_C', { id = 11, x = 100, comp = obj({ path = '/c1', m_Inventory = cargo }) })
    local carrier = obj({ path = '/World/Carrier_1' })
    local container = pawn('Container_1', 'BP_ContainerVehicle_C', { id = 22, comp = obj({ path = '/c2', m_Inventory = cargo }), parent = carrier })
    local driven = pawn('Bike_1', 'BP_Sandbike_CHOAM_C', { id = 33, comp = obj({ path = '/c3', m_Inventory = cargo }), seated = { {} } })
    local npc = pawn('Soldier_1', 'BP_Npc_SoldierBase_Character_Baked_C', { id = 44 })
    local pawns = { buggy, container, driven, npc }
    FindAllOf = function(class) if class == 'Pawn' then return pawns end end
    local list = G.vehicles()
    local byKey = {}
    for _, v in ipairs(list) do byKey[v.key] = v end
    check('vehicles: the three with cargo, not the NPC (its missing field is a placeholder that is not valid)',
        #list == 3 and byKey['11'] and byKey['22'] and byKey['33'] and not byKey['44'])
    check('vehicles: keyed by entity id, with class and place', byKey['11'].class == 'BP_Buggy_CHOAM_C' and byKey['11'].x == 100)
    check('vehicles: seats and carrying read', byKey['33'].seated == true and byKey['11'].seated == false
        and byKey['22'].attached == true and byKey['11'].attached == false)

    -- a base's area: its totem's big boxes (the small interaction sphere's box-like parts would not count)
    local function box(x, y, ex)
        return obj({ path = '/box', BoxExtent = { X = ex, Y = ex, Z = 11520 },
            K2_GetComponentScale = function() return { X = 1, Y = 1, Z = 1 } end,
            K2_GetComponentLocation = function() return { X = x, Y = y, Z = 767 } end,
            K2_GetComponentRotation = function() return { Yaw = 170 } end })
    end
    local boxes = { box(0, 0, 2690), box(5000, 0, 2690), box(0, 0, 50) }
    local totem = obj({ path = '/World/BP_Totem_C_1', EntityId = { m_Id = 777 },
        K2_GetComponentsByClass = function() local l = {} for _, b in ipairs(boxes) do l[#l + 1] = { get = function() return b end } end return l end })
    local boxClass = obj({ path = '/Script/Engine.BoxComponent' })
    local realFind = StaticFindObject
    StaticFindObject = function(path)
        if path == '/Script/Engine.BoxComponent' then return boxClass end
        if path == totem.path then return totem end
        return PLACEHOLDER
    end
    FindAllOf = function(class) if class == 'DunePlaceableBase' then return { obj({ path = '/other', EntityId = { m_Id = 1 } }), totem } end end
    local area = G.baseArea(777)
    check('base area: the totem\'s two plots (53.8 m), not its small box', #area == 2 and area[1].ex == 2690 and area[2].x == 5000
        and area[1].yaw == 170)
    check('base area: another base\'s totem is not found', #G.baseArea(999) == 0)

    -- a parked vehicle's cargo as an output; none while someone sits in it or it hangs from a carrier
    StaticFindObject = function(path)
        for _, p in ipairs(pawns) do if p.path == path then return p end end
        return PLACEHOLDER
    end
    local rec = G.vehicleCargo(buggy.path, 'Buggy')
    check('cargo: the buggy\'s, as an output (emptied, never filled)', rec and rec.kind == 'output' and rec.inv == cargo
        and rec.label == 'Buggy' and rec.slots == 35)
    check('cargo: not while someone sits in it', G.vehicleCargo(driven.path, 'Sandbike') == nil)
    check('cargo: not while carried', G.vehicleCargo(container.path, 'Cargo Container') == nil)
    check('cargo: not once the vehicle is gone', G.vehicleCargo('/World/Gone_1', 'Buggy') == nil)

    -- a gun's ammunition inventory, with the name of the part it belongs to
    local ROWS = { [433] = 'TankFire_6', [50] = 'TankHull_6' }
    local magazine = obj({ path = '/magazine' })
    local tank = pawn('Tank_1', 'BP_Tank_CHOAM_C', { id = 55, comp = obj({ path = '/c5', m_Inventory = cargo }) })
    pawns[#pawns + 1] = tank
    local function part(name, fields)
        fields.path, fields.GetFName = '/' .. name, function() return { ToString = function() return name end } end
        local o = obj(fields)
        return { get = function() return o end }
    end
    local parts = { part('ChassisMesh', {}), part('AmmoInventory_686', { m_Inventory = magazine, m_VehicleModuleUniqueId = 11 }) }
    tank.K2_GetComponentsByClass = function() return parts end
    tank.m_VehicleModules = { m_Items = setmetatable({ { UniqueID = 1, ModuleRowIdx = 50 }, { UniqueID = 11, ModuleRowIdx = 433 } },
        { __index = { GetArrayNum = function(t) return #t end } }) }
    tank.GetModuleIdFromModuleRowIndex = function(_, row) return { Name = { ToString = function() return ROWS[row] end } } end
    local gun = G.vehicleAmmo(tank.path)
    check('ammunition: the gun\'s inventory and its part', gun and gun.inv == magazine and gun.gun == 'TankFire_6')
    tank.GetModuleIdFromModuleRowIndex = nil
    gun = G.vehicleAmmo(tank.path)
    check('ammunition: a part that cannot be read has no name', gun and gun.inv == magazine and gun.gun == nil)
    parts[2] = nil
    check('ammunition: no gun, no inventory', G.vehicleAmmo(tank.path) == nil)
    StaticFindObject = realFind
end

-- ---- bringing a stack from another base (G.bring, G.rescue: building with every base's storage) --------------------
-- A world where moves into a full inventory, or one told to refuse, are refused (the game's cheat move refuses a move
-- without room); steps can fail by number, as above. "trade" is the staging inventory (the player's trading inventory),
-- "far" a storage of the other base, "c1"/"c2" this base's chests, "bp" the backpack.
local function world2(spec, o)
    o = o or {}
    local w = world(spec, o.fail)
    w.refuse = o.refuse or {}
    local inner = w.ops.move
    local function used(inv) local n = 0 for _ in pairs(inv.stacks) do n = n + 1 end return n end
    w.ops.move = function(id, inv)
        if w.refuse[inv.name] or used(inv) >= inv.slots then
            w.log[#w.log + 1] = 'move ' .. id .. ' > ' .. inv.name .. ' REFUSED'
            return false
        end
        return inner(id, inv)
    end
    w.ops.stack = function() return 100000 end
    w.ops.staging, w.ops.stagingLabel = w.inv.trade, 'your trading inventory'
    return w
end
local function total(inv, template)
    local n = 0
    for _, s in pairs(inv.stacks) do if s.template == template then n = n + s.count end end
    return n
end
local function count(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end
local function bring(w, id, n, dests, homes)
    local s = w.inv.far.stacks[id]
    local list, hl = {}, {}
    for i, name in ipairs(dests or { 'c1' }) do list[i] = w.inv[name] end
    for i, name in ipairs(homes or {}) do hl[i] = w.inv[name] end
    local r = G.bring(w.ops, { id = id, template = s.template, count = s.count }, n, w.inv.far, list, w.inv.bp, hl)
    return r.got, r.to, r.stuck, r.why
end

-- a whole stack into an empty chest
w = world2({ far = { S = { 'Oil', 500 } }, c1 = {}, bp = {}, trade = { slots = 10 } })
local got, where, stuck = bring(w, 'S', 500)
check('bring: a whole stack', got == 500 and where == w.inv.c1 and stuck == 0 and w.inv.c1.stacks.S.count == 500
    and next(w.inv.trade.stacks) == nil and next(w.inv.far.stacks) == nil)

-- part of the old base's 18001 Silicone onto the 2 the new base has: split, the rest home at once, the part merged
w = world2({ far = { S = { 'Silicone', 18001 } }, c1 = { E = { 'Silicone', 2 } }, bp = {}, trade = { slots = 10 } })
got, where, stuck = bring(w, 'S', 28)
check('bring: a part, merged onto the base\'s stack', got == 28 and where == w.inv.c1 and stuck == 0
    and w.inv.c1.stacks.E.count == 30 and w.inv.far.stacks.S.count == 17973 and next(w.inv.trade.stacks) == nil)
check('bring: part order (split in staging, the rest home at once, the part merged there)', trail(w) == "move S > trade; "
    .. "split S x28 in trade; move S > far; move E > trade; join S' > E x28 in trade; move E > c1")

-- the first chest refuses it (no room): the next one takes it
w = world2({ far = { S = { 'Oil', 100 } }, c1 = {}, c2 = {}, bp = {}, trade = { slots = 10 } }, { refuse = { c1 = true } })
got, where = bring(w, 'S', 40, { 'c1', 'c2' })
check('bring: refused by one chest, taken by the next', got == 40 and where == w.inv.c2 and w.inv.c2.stacks["S'"].count == 40
    and w.inv.far.stacks.S.count == 60 and next(w.inv.trade.stacks) == nil)

-- no chest takes it: the backpack does
w = world2({ far = { S = { 'Oil', 100 } }, c1 = {}, bp = {}, trade = { slots = 10 } }, { refuse = { c1 = true } })
got, where = bring(w, 'S', 40)
check('bring: no chest has room: into the backpack', got == 40 and where == w.inv.bp and w.inv.bp.stacks["S'"].count == 40
    and next(w.inv.trade.stacks) == nil)

-- room nowhere here: the part goes back to its base too; nothing brought, nothing lost
w = world2({ far = { S = { 'Oil', 100 } }, c1 = {}, bp = {}, trade = { slots = 10 } }, { refuse = { c1 = true, bp = true } })
local why
got, where, stuck, why = bring(w, 'S', 40)
check('bring: room nowhere here: all back in its base', got == 0 and why:find('no room') and stuck == 0
    and total(w.inv.far, 'Oil') == 100 and next(w.inv.trade.stacks) == nil and next(w.inv.c1.stacks) == nil)

-- the split refused: the stack back, nothing moved
w = world2({ far = { S = { 'Oil', 100 } }, c1 = {}, bp = {}, trade = { slots = 10 } }, { fail = { [2] = true } })
got, where, stuck, why = bring(w, 'S', 40)
check('bring: split refused: the stack back', got == 0 and why:find('split') and w.inv.far.stacks.S.count == 100
    and next(w.inv.trade.stacks) == nil)

-- the merge refused (step 5, the join): the chest's own stack back, the part beside it
w = world2({ far = { S = { 'Oil', 100 } }, c1 = { E = { 'Oil', 5 } }, bp = {}, trade = { slots = 10 } }, { fail = { [5] = true } })
got, where = bring(w, 'S', 40)
check('bring: merge refused: beside the chest\'s stack', got == 40 and where == w.inv.c1 and w.inv.c1.stacks.E.count == 5
    and w.inv.c1.stacks["S'"].count == 40 and next(w.inv.trade.stacks) == nil and w.inv.far.stacks.S.count == 60)

-- merged, but the merged stack can't go back into the first chest (step 6): the next chest takes it (this base keeps all)
w = world2({ far = { S = { 'Oil', 100 } }, c1 = { E = { 'Oil', 5 } }, c2 = {}, bp = {}, trade = { slots = 10 } }, { fail = { [6] = true } })
got, where = bring(w, 'S', 40, { 'c1', 'c2' })
check('bring: merged stack refused by its chest: into the next', got == 40 and where == w.inv.c2
    and total(w.inv.c1, 'Oil') + total(w.inv.c2, 'Oil') == 45 and next(w.inv.trade.stacks) == nil)

-- something left in staging from before goes into this base first, making room to split and merge
w = world2({ far = { S = { 'Oil', 100 } }, c1 = {}, bp = {}, trade = { slots = 4, X = { 'Stone', 7 }, Y = { 'Iron', 3 } } })
got = bring(w, 'S', 40)
check('bring: old leftovers in staging put away first, then the part brought', got == 40 and w.inv.c1.stacks.X.count == 7
    and w.inv.c1.stacks.Y.count == 3 and w.inv.c1.stacks["S'"].count == 40 and next(w.inv.trade.stacks) == nil)

-- no room to split and merge in staging (fewer than 3 free slots): nothing done
w = world2({ far = { S = { 'Oil', 100 } }, c1 = {}, bp = {}, trade = { slots = 2 } })
got, where, stuck, why = bring(w, 'S', 40)
check('bring: no room in staging: nothing moved', got == 0 and why:find('no room') and #w.log == 0)

-- live 2026-12-03: the stack's own storage is over-full and takes nothing back: the rest goes to another storage of
-- its base, the part arrives, nothing waits in staging
local function refuseFar(w0)
    local inner0 = w0.ops.move
    w0.ops.move = function(id, i)
        if i == w0.inv.far then w0.log[#w0.log + 1] = 'move ' .. id .. ' > far REFUSED' return false end
        return inner0(id, i)
    end
end
w = world2({ far = { S = { 'Silicone', 18001 } }, far2 = {}, c1 = { E = { 'Silicone', 2 } }, bp = {}, trade = { slots = 10 } })
refuseFar(w)
got, where, stuck = bring(w, 'S', 28, { 'c1' }, { 'far2' })
check('bring: the rest refused by its over-full storage: into another of its base (live case)', got == 28 and stuck == 0
    and w.inv.far2.stacks.S.count == 17973 and w.inv.c1.stacks.E.count == 30 and next(w.inv.trade.stacks) == nil)

-- ... and the part fits nowhere here either: it follows the rest into the other storage of its base
w = world2({ far = { S = { 'Oil', 100 } }, far2 = {}, c1 = {}, bp = {}, trade = { slots = 10 } }, { refuse = { c1 = true, bp = true } })
refuseFar(w)
got, where, stuck = bring(w, 'S', 40, { 'c1' }, { 'far2' })
check('bring: over-full source and no room here: all of it in its base\'s other storage', got == 0 and stuck == 0
    and total(w.inv.far2, 'Oil') == 100 and next(w.inv.trade.stacks) == nil)

-- the rest fits nowhere in its base: it comes here too (nothing lost; all of it arrived)
w = world2({ far = { S = { 'Oil', 100 } }, c1 = {}, bp = {}, trade = { slots = 10 } })
refuseFar(w)
got, where, stuck = bring(w, 'S', 40)
check('bring: the rest homeless: into this base, nothing stuck', got == 100 and stuck == 0
    and total(w.inv.c1, 'Oil') == 100 and next(w.inv.trade.stacks) == nil)

-- refused everywhere: it waits in the trading inventory (a sorter puts it away), reported as such
w = world2({ far = { S = { 'Oil', 100 } }, c1 = {}, bp = {}, trade = { slots = 10 } }, { refuse = { c1 = true, bp = true } })
refuseFar(w)
got, where, stuck, why = bring(w, 'S', 40)
check('bring: refused everywhere: reported stuck in staging, not lost', got == 0 and stuck == 1
    and total(w.inv.trade, 'Oil') == 100)

-- ---- the specialized storages (Ice and Blood): their rows, the game's rule for each, and the storages list -------------------
do
    local ROWS = { AmmoContainer_Placeable = 'Ammunition Chest', MedicalContainer_Placeable = 'Medical Storage Bin',
        OreContainer_Placeable = 'Mineral Vault', ComponentsContainer_Placeable = 'Salvage Locker',
        SandContainer_Placeable = 'Sand Silo', SchematicContainer_Placeable = 'Schematic Archive' }
    local allThere = true
    for row, label in pairs(ROWS) do
        allThere = allThere and G.SPECIALIZED_ROWS[row] == label and G.STORAGE_ROWS[row] == label and G.OUTPUT_ROWS[row] == nil
    end
    check('the six specialized storages are storages (not outputs), under the names the game shows', allThere)
    check('the Rapid Refinery is an output, emptied like the other refineries', G.OUTPUT_ROWS.FastRefinery_Placeable == 'Rapid Refinery'
        and G.STORAGE_ROWS.FastRefinery_Placeable == nil)
    check('the Ice Refinery is an output too', G.OUTPUT_ROWS.IceRefinery_Placeable == 'Ice Refinery'
        and G.STORAGE_ROWS.IceRefinery_Placeable == nil)

    local function name(text) return { ToString = function() return text end } end
    local function elem(v) return { get = function() return v end } end
    -- a row of the game's table as UE4SS shows it: the items are a set (its callback gets the element), the tags an array
    -- (the index, then the element)
    local function row(items, tags, invert, fail)
        local stats = { bInvertListLogic = invert or false }
        stats.AllowedItems = { ForEach = function(_, f)
            for _, t in ipairs(items) do f(elem({ Name = name(t) })) end
            if fail then error('read failed') end
        end }
        stats.AllowedTags = { GameplayTags = { ForEach = function(_, f)
            for i, t in ipairs(tags) do f(i - 1, elem({ TagName = name(t) })) end
        end } }
        return { ContainerItemStats = stats }
    end
    local rows = {
        AmmoContainer_Placeable = row({ 'WeldingMaterial', 'SurveyProbe_1' }, { 'Items.Ammo' }),
        SandContainer_Placeable = row({ 'SpiceSand' }, {}, true),
        OreContainer_Placeable = row({}, {}),                                       -- nothing read: not a rule
        MedicalContainer_Placeable = row({ 'AntiRadiationPill' }, { 'Items.Consumables.Health' }, false, true), -- fails midway
    }
    local dt = { IsValid = function() return true end, FindRow = function(_, r) return rows[r] end }
    local ammo = G.readRule(dt, 'AmmoContainer_Placeable')
    check('readRule: the listed templates, the tags and the name', ammo and ammo.items.WeldingMaterial and ammo.items.SurveyProbe_1
        and #ammo.tags == 1 and ammo.tags[1] == 'Items.Ammo' and ammo.invert == false and ammo.label == 'Ammunition Chest')
    local sand = G.readRule(dt, 'SandContainer_Placeable')
    check('readRule: templates only, and the inverted flag', sand and sand.items.SpiceSand and #sand.tags == 0 and sand.invert == true)
    check('readRule: a row that is missing, empty, or fails midway is no rule (a part would let in too much or too little)',
        G.readRule(dt, 'SchematicContainer_Placeable') == nil and G.readRule(dt, 'OreContainer_Placeable') == nil
        and G.readRule(dt, 'MedicalContainer_Placeable') == nil)

    -- the storages of a base, with fake actors
    local function inventory(id) return { IsValid = function() return true end, GetFullName = function() return 'ItemInventory /T/' .. id end,
        m_InitialMaxItemCount = 150, m_MaxItemVolume = 5000 } end
    local function actor(rowName, totem, custom, output)
        local comp = { IsValid = function() return true end, m_Inventory = inventory(rowName .. totem) }
        local a = { IsValid = function() return true end, m_BuildingType = { Name = name(rowName) }, m_bIsHologram = false,
            m_TotemOwnerEntityId = { m_Id = totem }, m_PlaceableDisplayCustomName = name(custom or ('##' .. rowName)) }
        if output then a.m_OutcomeInventoryComponent = comp else a.m_ContainerInventoryComponent = comp end
        return a
    end
    local world = { actor('AmmoContainer_Placeable', 1), actor('GenericContainer_Placeable', 1),
        actor('FastRefinery_Placeable', 1, nil, true), actor('AmmoContainer_Placeable', 2),
        actor('MedicalContainer_Placeable', 1),
        actor('IceRefinery_Placeable', 4, nil, true), -- base 4: an Ice Refinery with an output inventory
        actor('IceRefinery_Placeable', 5), actor('Recycler_Placeable', 5) } -- base 5: neither has one, only a container
    local realTime, now, loads, found = os.time, 1000, 0, nil
    os.time = function() return now end
    FindAllOf = function(class) if class == 'DunePlaceableBase' then return world end end
    StaticFindObject = function(path) if path:find('DT_ItemTableContainerItems', 1, true) then return found end end
    LoadAsset = function() loads = loads + 1 return found end
    local list, unread = G.storages(1)
    check('storages: the game\'s table can\'t be found: the specialized ones are left out and counted, the rest listed',
        #list == 2 and unread == 2 and list[1].row ~= 'AmmoContainer_Placeable' and list[2].row ~= 'AmmoContainer_Placeable')
    check('storages: ... the table was asked for with LoadAsset too', loads == 1)
    list, unread = G.storages(1)
    check('storages: not looked for again at once', loads == 1 and unread == 2)
    found = dt
    now = now + 31
    list, unread = G.storages(1)
    local byRow = {}
    for _, s in ipairs(list) do byRow[s.row] = s end
    check('storages: found later: the Ammunition Chest is listed with its rule, the Medical Storage Bin (its row can\'t be read) is not',
        #list == 3 and unread == 1 and byRow.AmmoContainer_Placeable and byRow.MedicalContainer_Placeable == nil
        and byRow.AmmoContainer_Placeable.specialized.items.WeldingMaterial)
    check('storages: it is a storage, named as the game names it, with its slots and volume',
        byRow.AmmoContainer_Placeable.kind == 'storage' and byRow.AmmoContainer_Placeable.label == 'Ammunition Chest'
        and byRow.AmmoContainer_Placeable.name == '' and byRow.AmmoContainer_Placeable.slots == 150
        and byRow.AmmoContainer_Placeable.volume == 5000)
    check('storages: an ordinary chest has no rule; the Rapid Refinery is an output', byRow.GenericContainer_Placeable.specialized == nil
        and byRow.FastRefinery_Placeable.kind == 'output' and byRow.FastRefinery_Placeable.label == 'Rapid Refinery')
    local other = G.storages(2)
    check('storages: only the base asked for', #other == 1 and other[1].row == 'AmmoContainer_Placeable')
    local ice = G.storages(4)
    check('storages: an Ice Refinery with an output inventory is listed as an output, emptied',
        #ice == 1 and ice[1].kind == 'output' and ice[1].label == 'Ice Refinery')
    local bare = G.storages(5)
    check('storages: a machine with no output inventory is left alone, its container could be what it works from (the Ice Refinery);'
        .. ' only the Recycler\'s container is its output', #bare == 1 and bare[1].row == 'Recycler_Placeable'
        and bare[1].kind == 'output')
    os.time = realTime
end

-- the crafted item's name in a crafting window's title (live 2026-12-03: "Melange Spiced Liquor [x5]")
check('craft title: the count of a recipe making several is left out', G.craftTitle('Melange Spiced Liquor [x5]')
    == 'Melange Spiced Liquor' and G.craftTitle('Healkit Mk6') == 'Healkit Mk6' and G.craftTitle(nil) == ''
    and G.craftTitle('Fuel Cell [x12] ') == 'Fuel Cell')

-- the game's data tables are never kept: after a world load (a trip to another map) the game has other table objects and the old ones are freed, and a
-- lookup in a freed one crashes the game (2026-12-12 06:15, a minute after a trip, on picking a piece: G.piece, then G.recipe)
do
    local PATHS = { structures = '/Game/Dune/Systems/Building/Data/CDT_BuildingData.CDT_BuildingData',
        placeables = '/Game/Dune/Systems/Building/Data/CDT_PlaceableData.CDT_PlaceableData',
        groups = '/Game/Dune/Systems/Building/Data/CDT_BuildableGroupData.CDT_BuildableGroupData',
        recipes = '/Game/Dune/Systems/Crafting/DT_ItemsCraftingRecipes.DT_ItemsCraftingRecipes' }
    local function nm(v) return { ToString = function() return v end } end
    local function got(v) return { get = function() return v end } end
    local function generation(address)
        local gen = { freed = false, lookups = 0 }
        local function tbl(rows)
            return { IsValid = function() return true end, GetAddress = function() return address end,
                FindRow = function(_, name)
                    gen.lookups = gen.lookups + 1
                    if gen.freed then error('lookup in a freed table') end
                    return rows(name)
                end }
        end
        gen.structures = tbl(function(name)
            if name:match('^Piece_') then
                return { m_DisplayName = nm(name), m_BuildableGroupType = { Name = nm('Foundation') }, m_BuildableTier = { Name = nm('Tier1') } }
            end
        end)
        gen.placeables = tbl(function() return nil end)
        gen.groups = tbl(function(name)
            if name == 'Foundation' then
                return { m_BuildableTierData = { ForEach = function(_, f)
                    f(got({ Name = nm('Tier1') }), got({ m_PlacementCosts = { ForEach = function(_, g) g(got({ Name = nm('Stone') }), got(10)) end } }))
                end } }
            end
        end)
        gen.recipes = tbl(function(id)
            if id:match('^Recipe_') then
                return { Recipe = { Outcome = { ForEach = function(_, f) f(got({ Name = nm('Item_' .. id) })) end },
                    IngredientsPerQuality = { ForEach = function(_, f)
                        f(1, got({ Ingredients = { ForEach = function(_, g) g(got({ Name = nm('Plastone') }), got({ Amount = 4 })) end } }))
                    end } } }
            end
        end)
        return gen
    end
    local live = {}
    local gone = { IsValid = function() return false end }
    local realFind, realPrint = StaticFindObject, _G.print
    StaticFindObject = function(path) return live[path] or gone end
    local said = {}
    _G.print = function(text) said[#said + 1] = text end
    local function load(gen) for k, path in pairs(PATHS) do live[path] = gen[k] end end

    local first = generation(1001)
    load(first)
    local a = G.piece('Piece_A')
    check('tables: a piece is read from the tables the game has', a and a.name == 'Piece_A' and a.base.Stone == 10)
    local r = G.recipe('Recipe_A', 0)
    check('tables: a recipe is read from the tables the game has', r and r.outcome == 'Item_Recipe_A' and r.base.Plastone == 4)
    local before = first.lookups
    check('tables: a piece and a recipe already read are not looked up again', G.piece('Piece_A') == a and G.recipe('Recipe_A', 0) == r
        and first.lookups == before)

    first.freed = true -- the world load: other tables, the old ones freed
    load(generation(2002))
    local b = G.piece('Piece_B')
    check('tables: the next piece is read from the new tables, not from the freed ones', b and b.name == 'Piece_B' and b.base.Stone == 10)
    local r2 = G.recipe('Recipe_B', 0)
    check('tables: the next recipe is read from the new table', r2 and r2.outcome == 'Item_Recipe_B')
    local text = table.concat(said)
    check('tables: a table that is another object is logged', text:find('CDT_BuildingData', 1, true) and text:find('another object now', 1, true))
    check('tables: a piece read before the world load keeps its facts', G.piece('Piece_A') == a)

    StaticFindObject, _G.print = realFind, realPrint
end

do -- the prompt's title: written, and redrawn at once while it is on screen (WiseCore's shared prompt_title.lua)
    local realFindAll, realFText = FindAllOf, FText
    local onScreen = ''
    local view = { IsValid = function() return true end, IsVisible = function() return true end,
        m_TargetName = { IsValid = function() return true end, GetText = function() return { ToString = function() return onScreen end } end,
            SetText = function(_, t) onScreen = t:ToString() end } }
    FindAllOf = function(class) if class == 'W_InteractionFeedbackView_C' then return { view } end end
    FText = function(s) return { ToString = function() return s end } end
    local comp = { IsValid = function() return true end, GetAddress = function() return 0x4242 end, m_InteractableDisplayName = FText('Small Storage Container') }
    local actor = { m_InteractionsComponent = comp }
    G.setHeader(actor, 'Storage Sorter\nSorting this base')
    check('title: the first title replaces the game\'s text', comp.m_InteractableDisplayName:ToString() == 'Storage Sorter\nSorting this base')
    onScreen = 'Storage Sorter\nSorting this base' -- the player looks at the sorter
    G.setHeader(actor, 'Storage Sorter\nSorting: 3 stacks moved')
    check('title: a changed title is on the screen at once, without looking away', onScreen == 'Storage Sorter\nSorting: 3 stacks moved')
    onScreen = 'Small Storage Container' -- a chest of the game is on screen now
    G.setHeader(actor, 'Storage Sorter\nSorting: 4 stacks moved')
    check('title: a prompt of another piece is left alone', onScreen == 'Small Storage Container')
    FindAllOf, FText = realFindAll, realFText
end

-- ---- which crafting window the mod touches: a station's only (the personal one and the not-set-up ones are left alone) -------------------
-- Live 2026-12-14: the personal crafting window (player menu) has the pawn as its instigator and its component's owner, and reading
-- m_TotemOwnerEntityId on the pawn gives a userdata (UE4SS's TrivialObject), not nil: the old check ("not 0") took it for a station of a base. A panel
-- with no instigator crashed the game's own redraw (a reporter, 2026-12-14).
do
    local function obj(t)
        t.IsValid = t.IsValid or function() return true end
        t.GetAddress = t.GetAddress or function(self) return self.addr end
        t.GetFullName = function(self) return 'X ' .. self.path end
        return t
    end
    local GONE = { IsValid = function() return false end }
    local TRIVIAL = io.stdout -- a userdata, as UE4SS's TrivialObject is
    local pawn = obj({ path = '/Pawn', addr = 1 })
    pawn.m_PersonalCraftingComponent = obj({ path = '/Pawn.CraftingComponent', addr = 2, GetOwner = function() return pawn end })
    pawn.m_TotemOwnerEntityId = { m_Id = TRIVIAL } -- the property the pawn does not have
    local pc = obj({ path = '/PC', addr = 3, K2_GetPawn = function() return pawn end })
    local placeable = obj({ path = '/Placeable', addr = 4, m_TotemOwnerEntityId = { m_Id = 7554225059888689570 } })
    local outside = obj({ path = '/Outside', addr = 5, m_TotemOwnerEntityId = { m_Id = 0 } })
    local redraws = {}
    local function slotsPanel(title)
        return obj({ path = '/Rr', addr = 100, m_Slots = { ForEach = function() end },
            m_Title = obj({ path = '/Title', addr = 101, GetText = function() return { ToString = function() return title end } end }) })
    end
    local function panel(name, addr, o)
        local p = obj({ path = '/Panel/' .. name, addr = addr, m_CraftingInstigator = o.instigator or GONE, m_CraftingComponent = o.comp or GONE,
            m_RequiredResourcesPanel = o.rr or slotsPanel('Healkit Mk6'),
            IsVisible = function() return o.visible ~= false end,
            UpdateRequiredResourcesSection = function() redraws[#redraws + 1] = name end })
        return p
    end
    local stationComp = obj({ path = '/Placeable.Comp', addr = 6, GetOwner = function() return placeable end })
    local outsideComp = obj({ path = '/Outside.Comp', addr = 7, GetOwner = function() return outside end })
    local personal = panel('personal', 10, { instigator = pawn, comp = pawn.m_PersonalCraftingComponent })
    local personalNoProp = panel('personal2', 11, { instigator = pawn, comp = obj({ path = '/Other.Comp', addr = 8, GetOwner = function() return pawn end }) })
    local station = panel('station', 12, { instigator = pawn, comp = stationComp })
    local fresh = panel('fresh', 13, { comp = stationComp })                      -- shown, not set up: no instigator (the crash)
    local hidden = panel('hidden', 14, { instigator = pawn, comp = stationComp, visible = false })
    local nowhere = panel('nowhere', 15, { instigator = pawn, comp = outsideComp }) -- a station outside any base
    local trivial = panel('trivial', 16, { instigator = pawn, comp = obj({ path = '/Thing.Comp', addr = 9,
        GetOwner = function() return obj({ path = '/Thing', addr = 20, m_TotemOwnerEntityId = { m_Id = TRIVIAL } }) end }) })
    local all = {}
    local realFind, realFirst, realPrint = FindAllOf, FindFirstOf, _G.print
    local said = {}
    _G.print = function(t) said[#said + 1] = t end
    FindAllOf = function(class) if class == 'CraftingPanel' then return all end end
    FindFirstOf = function(class) if class == 'PlayerController' then return pc end end
    local function only(...) all = { ... } redraws = {} end

    only(personal)
    check('crafting window: the personal window is not a station (no base, no window, no redraw)',
        G.craftBase() == nil and G.craftWindow() == nil and G.redrawCrafting() == false and #redraws == 0)
    only(personalNoProp)
    check('crafting window: a component owned by the pawn is the personal window even without m_PersonalCraftingComponent',
        G.craftBase() == nil and G.redrawCrafting() == false and #redraws == 0)
    only(fresh)
    check('crafting window: a shown panel with no instigator is never redrawn (the reporter\'s crash)',
        G.craftBase() == nil and G.craftWindow() == nil and G.redrawCrafting() == false and #redraws == 0)
    only(nowhere)
    check('crafting window: a station outside any base is left alone', G.craftBase() == nil and G.redrawCrafting() == false)
    only(trivial)
    check('crafting window: a userdata where the base should be is not a base', G.craftBase() == nil and G.redrawCrafting() == false)
    only(hidden)
    check('crafting window: a hidden panel is not the open window', G.craftBase() == nil and G.redrawCrafting() == false)

    only(station)
    local w = G.craftWindow()
    check('crafting window: a station\'s window is read (base, title) and redrawn', G.craftBase() == 7554225059888689570
        and w and w.totem == 7554225059888689570 and w.title == 'Healkit Mk6' and w.pawn == pawn and G.redrawCrafting() == true
        and #redraws == 1 and redraws[1] == 'station')

    only(personal, fresh, hidden, nowhere, trivial, station) -- the real game has them all at once: the station's is found among the others
    check('crafting window: the station\'s window is found among panels that must be left alone',
        G.craftBase() == 7554225059888689570 and G.redrawCrafting() == true and #redraws == 1 and redraws[1] == 'station')
    only(station, personal)
    check('crafting window: and when the personal window is open too, only the station is redrawn',
        G.redrawCrafting() == true and #redraws == 1 and redraws[1] == 'station')

    -- a hook's self: the panel the game's function ran on
    local function hookSelf(p) return { get = function() return p end } end
    check('hook: the station panel\'s own event counts, even before it shows', G.hookPanel(hookSelf(station)) ~= nil and G.hookPanel(hookSelf(
        panel('station2', 17, { instigator = pawn, comp = stationComp, visible = false }))) ~= nil)
    check('hook: the personal window\'s event, a panel with no instigator, a station outside a base do not',
        G.hookPanel(hookSelf(personal)) == nil and G.hookPanel(hookSelf(fresh)) == nil and G.hookPanel(hookSelf(nowhere)) == nil
        and G.hookPanel(hookSelf(GONE)) == nil and G.hookPanel({ get = function() error('boom') end }) == nil)

    -- the log says it once per panel and reason, not at every tick
    only(personal)
    for _ = 1, 5 do G.craftBase() end
    local lines = 0
    for _, t in ipairs(said) do if t:find('personal crafting window): /Panel/personal\n', 1, true) then lines = lines + 1 end end
    check('crafting window: the personal window is named in the log once', lines == 1)
    local text = table.concat(said)
    check('crafting window: the missing instigator is named in the log', text:find('no crafting instigator', 1, true) ~= nil)

    FindAllOf, FindFirstOf, _G.print = realFind, realFirst, realPrint
end

print(string.format('game_test: %d passed, %d failed', passed, failed))
os.exit(failed == 0 and 0 or 1)
