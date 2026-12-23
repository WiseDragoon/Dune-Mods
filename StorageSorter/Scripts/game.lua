-- Storage Sorter: the game side (UE4SS Lua, game thread only). Finds a base's storages, reads their items through the
-- native bridge (WiseCore's shared native.lua) and moves stacks. Every operation here was verified live on 2026-11-28
-- (MODDING-NOTES, "Inventories and items"):
--   - an inventory's items: a TArray<int64> of item ids by slot (0 = empty) at m_VolumeTracker - 144, read from memory;
--   - its checksum (+0x32c) changes with every change of its content, so items are re-read only when it changed;
--   - an item's data: FglGetGameItemStaticDataComponent, whose output points to itself at +504 (set before the call;
--     zero there made the game fault), count at +492; display names from the item tables;
--   - a whole stack moves with InventoryCheatManager:InventoryMoveItem (the game's server-side move, any inventory);
--   - a merge needs a join action, and the server allows those only in the player's own inventories (or a container
--     in use), so a merge goes through one the player owns: target stack in, incoming stack in, join, target stack
--     back. The P2P trading inventory (10 slots, no volume limit, unused in single-player) takes any stack; the
--     backpack (limited volume) is the fallback;
--   - the Trash Bin's recycling (2026-11-29): the Recycler window's own request, which recycles only from the backpack
--     and only for a player a few metres from the Recycler (G.recycle).
--
-- RULE: check valid(o) before using any object from a property or a lookup: UE4SS's own methods on a null object crash
-- the game, and pcall cannot catch that. No UObject is kept between passes (storages are found again each pass); the
-- caches key on paths, item ids and templates. Item ids last one world: G.forgetWorld drops what was learned about the
-- last one when another loads.
local G = {}
local DIR = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/[^/]+$') or '.' -- this file's folder
local lists = dofile(DIR .. '/lists.lua')
local plan = dofile(DIR .. '/plan.lua')

local SCRIPT = '/Script/DuneSandbox.'
-- Sorters and trash bins are WiseCore pieces (WiseCore/pieces.lua): actors of the Small Storage Container's class
-- (shared with the game's containers and other mods' pieces) whose building type (row) is ours. Both names are
-- written into saves: never change them once pieces are placed.
G.SORTER_CLASS = 'BP_SpiceSiloContainer_C'
G.SORTER_ROW = 'WC_StorageSorter'
-- The specialized storages (Ice and Blood): they take only some items, by a rule of the game's (G.readRule reads it).
-- Names as the game shows them (read live 2026-12-07).
G.SPECIALIZED_ROWS = {
    AmmoContainer_Placeable = 'Ammunition Chest', MedicalContainer_Placeable = 'Medical Storage Bin',
    OreContainer_Placeable = 'Mineral Vault', ComponentsContainer_Placeable = 'Salvage Locker',
    SandContainer_Placeable = 'Sand Silo', SchematicContainer_Placeable = 'Schematic Archive',
}
G.STORAGE_ROWS = { -- input and output: the storages that receive items (and the specialized ones, added below)
    GenericContainer_Placeable = 'Chest', SpiceSilo_Placeable = 'Small Storage Container',
    StorageContainer_Placeable = 'Storage Container', MediumStorageContainer_Placeable = 'Medium Storage Container',
}
for row, label in pairs(G.SPECIALIZED_ROWS) do G.STORAGE_ROWS[row] = label end
G.OUTPUT_ROWS = { -- output only: emptied, never filled (their output inventory; the Recycler's only inventory, below)
    Recycler_Placeable = 'Recycler', SmallOreRefinery_Placeable = 'Small Ore Refinery',
    MediumOreRefinery_Placeable = 'Medium Ore Refinery', LargeOreRefinery_Placeable = 'Large Ore Refinery',
    SmallChemicalRefinery_Placeable = 'Small Chemical Refinery', MediumChemicalRefinery_Placeable = 'Medium Chemical Refinery',
    SpiceRefinery_Placeable = 'Spice Refinery', MediumSpiceRefinery_Placeable = 'Medium Spice Refinery',
    LargeSpiceRefinery_Placeable = 'Large Spice Refinery',
    FastRefinery_Placeable = 'Rapid Refinery', -- Ice and Blood; its output is m_OutcomeInventoryComponent like the others'
    IceRefinery_Placeable = 'Ice Refinery', -- Ice and Blood; its output inventory not read yet (left alone if it has none)
    -- the sorter's own storage (its base's 10 slots; its prompt has no Open): other mods can put items there (a
    -- Radiation Shielded Latticing was found in it, live 2026-11-29), and nobody could take them out
    WC_StorageSorter = 'Storage Sorter',
}
local CHECKSUM_AT = 0x32c                           -- ItemInventory: uint32, changes with every change of its content
local TEMPLATE_AT, DATABASE_AT, TAGS_AT = 96, 112, 128 -- GameItemStaticData (reflected)
local SIZE_AT, COUNT_AT, SELF_AT = 288, 492, 504    -- ItemSize (reflected), stack count, the wrapper's self pointer
local STACK_AT = 64                                 -- ItemStackAndDurability wrapper: the current stats (MaxStackSize)
local UNLIMITED = 2147483647
local MERGE, SPLIT = 24, 25                         -- EInventoryItemAddReason::StackMerge, StackSplit

local N                    -- WiseCore's shared native.lua
local L = {}               -- ItemInventory offsets, from reflection: items, entity
local A = {}               -- item accessors: { lib, fn, out, ret }
local itemCache = {}       -- item id -> { template, db, size, tags } (fixed for an id)
local invCache = {}        -- inventory path -> { checksum, items }
local names = {}           -- template -> display name
local stacks = {}          -- template -> most per slot
local itemTables           -- paths of the item data tables
local allNames             -- every item's display name in the game (item tables), once read
local joinOffsets          -- InventoryActionJoinItems field offsets
local splitOffsets         -- InventoryActionSplitItem field offsets
local recycleOffsets       -- PlaceableActionRecycleItem field offsets
local stagingPaths = {}   -- inventory name -> path (the player's own inventories used for staging)
-- Where merges happen, best first: { name (the end of the inventory's path), label, dedicated (nothing else puts items
-- there, so whatever is left in it is ours and gets sorted) }.
local STAGING = {
    { name = 'P2pTradingInventory.P2pTradingInventory_Inner', label = 'your trading inventory', dedicated = true },
    { name = 'BackpackInventory.BackpackInventory_Inner', label = 'your backpack', dedicated = false },
}

local function call(f)
    local ok, v = pcall(f)
    if ok then return v end
    return nil
end
G.call = call

local function valid(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end
G.valid = valid

local function find(path)
    if path == nil then return nil end
    local o = StaticFindObject(path)
    if valid(o) then return o end
    return nil
end

local function pathOf(o) return o:GetFullName():match('^%S+ (.+)$') end

local function accessor(lib, fname, outName, size)
    local l, f = find(SCRIPT .. 'Default__' .. lib), find(SCRIPT .. lib .. ':' .. fname)
    if not (l and f) then return nil end
    local params = N.params(f)
    local out, ret = params and params[outName], params and params.ReturnValue
    if not (out and ret and out.size == size) then return nil end
    return { lib = l, fn = f, out = out.offset, ret = ret.offset }
end

-- The static data wrapper must still be { GameItemStaticData (504 bytes) @0, self pointer @504 }.
local function staticLayoutOk(fn)
    local ok = false
    fn:ForEachProperty(function(p)
        local _, wrapper = N.kind(p)
        if wrapper and p:GetFName():ToString() == 'OutGameItemStaticDataComponent' then
            wrapper:ForEachProperty(function(q)
                local _, data = N.kind(q)
                if data and q:GetOffset_Internal() == 0 and N.size(data, 'struct') == 504 then ok = true end
            end)
        end
    end)
    return ok
end

-- Sets the module up; false and a reason if this game build is not the one it knows.
function G.init(native)
    N = native
    if not N.available() then return false, 'the native helper (WiseCore\'s dlls/main.dll, version ' .. N.VERSION .. ') is not loaded: is WiseCore installed and up to date?' end
    local cls = find(SCRIPT .. 'ItemInventory')
    if not cls then return false, 'no ItemInventory class' end
    cls:ForEachProperty(function(p)
        local name = p:GetFName():ToString()
        if name == 'm_VolumeTracker' then L.items = p:GetOffset_Internal() - 144 end
        if name == 'EntityId' then L.entity = p:GetOffset_Internal() end
    end)
    if not (L.items and L.entity) then return false, 'the ItemInventory layout has changed' end
    A.static = accessor('GameItemStaticDataComponent_BlueprintAcessLibrary', 'FglGetGameItemStaticDataComponent',
        'OutGameItemStaticDataComponent', 512)
    A.stack = accessor('ItemStackAndDurabilityComponent_BlueprintAcessLibrary', 'FglGetItemStackAndDurabilityComponent',
        'OutItemStackAndDurabilityComponent', 80)
    if not (A.static and A.stack and staticLayoutOk(A.static.fn)) then return false, 'an item accessor has changed' end
    return true
end

function G.player()
    local pc = FindFirstOf('PlayerController')
    if not valid(pc) then return nil end
    local pawn = call(function() return pc:K2_GetPawn() end)
    if not valid(pawn) then return nil end
    return pc, pawn
end

-- ---- reading -----------------------------------------------------------------------------------------------------
local function checksumOf(inv)
    local b = N.read(inv:GetAddress() + CHECKSUM_AT, 4)
    return b and (string.unpack('<I4', b)) or nil
end

-- An inventory's checksum (changes with every change of its content), or nil.
function G.checksum(inv) return checksumOf(inv) end

local function entityOf(inv)
    local b = N.read(inv:GetAddress() + L.entity, 8)
    return b and N.u64(b, 0) or nil
end

-- The item ids by slot ({ [slot] = id }, 0 = empty) and the slot list's length, or nil if unreadable.
local function slotIds(inv)
    local head = N.read(inv:GetAddress() + L.items, 16)
    if not head then return nil end
    local a = N.array(head, 0)
    if a.count == 0 then return {}, 0 end
    if a.count < 0 or a.count > 4096 or a.data < 0x10000 then return nil end
    local bytes = N.read(a.data, a.count * 8)
    if not bytes then return nil end
    local ids = {}
    for i = 0, a.count - 1 do ids[i] = N.u64(bytes, i * 8) end
    return ids, a.count
end

local function slotOf(inv, id)
    for slot, v in pairs(slotIds(inv) or {}) do if v == id then return slot end end
    return nil
end

-- The first empty slot of an inventory, or nil.
local function emptySlot(inv)
    local ids, n = slotIds(inv)
    if not ids then return nil end
    for i = 0, n - 1 do if ids[i] == 0 then return i end end
    if n < (call(function() return inv.m_InitialMaxItemCount end) or 0) then return n end
    return nil
end

local function freeSlots(inv)
    local ids, n = slotIds(inv)
    if not ids then return 0 end
    local free = math.max(0, (call(function() return inv.m_InitialMaxItemCount end) or 0) - n)
    for i = 0, n - 1 do if ids[i] == 0 then free = free + 1 end end
    return free
end

local function tagsOf(raw, at)
    local list = {}
    local a = N.array(raw, at) -- FGameplayTagContainer.GameplayTags: TArray<FName>
    if a.count <= 0 or a.count > 64 or a.data < 0x10000 then return list end
    local bytes = N.read(a.data, a.count * 8)
    for i = 0, (bytes and a.count or 0) - 1 do
        local name = N.name(bytes, i * 8)
        if name then list[#list + 1] = name end
    end
    return list
end

-- An item's data, or nil: { id, template, count, db, size, tags }. The count is read each time, the rest cached.
function G.item(pawn, id)
    local s = A.static
    local raw = N.call(s.lib, s.fn, { WorldContextObject = N.ptr(pawn), InEntityId = N.pack(id) },
        { { at = s.out + SELF_AT, to = s.out } })
    if not raw or N.u8(raw, s.ret) ~= 0 then return nil end
    local c = itemCache[id]
    if not c then
        c = { template = N.name(raw, s.out + TEMPLATE_AT), db = raw:sub(s.out + DATABASE_AT + 1, s.out + DATABASE_AT + 8),
            size = N.f32(raw, s.out + SIZE_AT), tags = tagsOf(raw, s.out + TAGS_AT) }
        if not c.template then return nil end
        itemCache[id] = c
    end
    return { id = id, template = c.template, count = N.i32(raw, s.out + COUNT_AT), db = c.db, size = c.size, tags = c.tags }
end

-- The template and database id (8 raw bytes) of a GameItemStaticData struct at `addr` in memory (the item data behind a window's list entry
-- holds one: the Recycler's), or nil when it cannot be read.
function G.staticAt(addr)
    local raw = N.read(addr, TAGS_AT)
    local template = raw and N.name(raw, TEMPLATE_AT)
    if not template then return nil end
    return { template = template, db = raw:sub(DATABASE_AT + 1, DATABASE_AT + 8) }
end

-- Like staticAt, for the struct that the pointer stored at `addr` points to (a vendor window's list item holds one: its item's), or nil.
function G.staticAtPointer(addr)
    local raw = N.read(addr, 8)
    local ptr = raw and string.unpack('<I8', raw)
    if not ptr or ptr < 0x10000 or ptr > 0x7FFFFFFFFFFF then return nil end
    return G.staticAt(ptr)
end

-- A storage's items: { { slot, id, template, count } } sorted by slot, cached until its checksum changes; nil if
-- unreadable. Callers get the cached list: copy it before changing it.
function G.items(pawn, inv)
    local sum = checksumOf(inv)
    if not sum then return nil end
    local key = pathOf(inv)
    local c = invCache[key]
    if c and c.checksum == sum then return c.items end
    local ids = slotIds(inv)
    if not ids then return nil end
    local items = {}
    for slot, id in pairs(ids) do
        if id ~= 0 then
            local it = G.item(pawn, id)
            if not it then return nil end -- try again next pass
            items[#items + 1] = { slot = slot, id = id, template = it.template, count = it.count }
        end
    end
    table.sort(items, function(a, b) return a.slot < b.slot end)
    invCache[key] = { checksum = sum, items = items }
    return items
end

local function findItemTables()
    if itemTables then return itemTables end
    itemTables = {}
    for _, dt in ipairs(FindAllOf('DataTable') or {}) do
        if valid(dt) and call(function() return dt.RowStruct:GetFName():ToString() end) == 'BaseItemTableRow' then
            itemTables[#itemTables + 1] = pathOf(dt)
        end
    end
    return itemTables
end

-- What an item table row is: a schematic (its tags say so, or its description does: a hundred schematics are named like the
-- item, "Sandbike", "Suspensor Belt", and some have no schematic tag; read live 2026-11-28) and a quest item or
-- a skill (plan.namesNothing: a Landsraad note, a contract's cargo, read live 2026-12-13; "Dash"). Both answers, from one pass over
-- the tags.
-- The description only tells it in English; for the other languages, plan.isSchematicId goes by the row's name (see G.itemNames).
local function rowKind(row)
    local desc = call(function() return row.StaticData.ShortDesc:ToString() end) or ''
    local schematic, quest = desc:find('^Schematic') ~= nil, false
    pcall(function()
        row.StaticData.ItemTags.GameplayTags:ForEach(function(_, t)
            local tag = t:get().TagName:ToString()
            if tag:find('^Items%.Schematics') then schematic = true end
            if plan.namesNothing(tag) then quest = true end
        end)
    end)
    return schematic, quest
end

-- Every item's display name in the game, from the item tables (read once, about 4000 rows): { name, ...,
-- schematic = { [name] = true } (names only schematics have), quest = { [name] = true } (names only quest items and skills have) }.
-- Also fills the template -> name cache. The planner uses them so that a storage named after an item reads as that item
-- even when nobody holds it (plan.lua, which also leaves out the quest names and the placeholder rows).
function G.itemNames()
    if allNames then return allNames end
    local list, seen, schematic, byId, real, quest, usual = {}, {}, {}, {}, {}, {}, {}
    for _, path in ipairs(findItemTables()) do
        local dt = find(path)
        if dt then
            pcall(function()
                dt:ForEachRow(function(template, row)
                    local name = call(function() return row.StaticData.Name:ToString() end)
                    if name and name ~= '' then
                        names[template] = names[template] or name
                        if not seen[name] then seen[name] = true list[#list + 1] = name end
                        local isSchematic, isQuest = rowKind(row)
                        if isSchematic then schematic[name] = true
                        elseif plan.isSchematicId(template) then byId[name] = true
                        else real[name] = true end
                        if isQuest then quest[name] = true else usual[name] = true end
                    end
                end)
            end)
        end
    end
    list.language = plan.languageOf(list)
    local said = list.language.english and real or schematic -- what a row is that only its name calls a schematic
    for name in pairs(byId) do said[name] = true end
    for name in pairs(real) do schematic[name] = nil end
    for name in pairs(usual) do quest[name] = nil end
    list.schematic, list.quest = schematic, quest
    if #list > 0 then allNames = list end
    return list
end

local function displayName(template)
    if names[template] then return names[template] end
    for _, path in ipairs(findItemTables()) do
        local dt = find(path)
        local row = dt and call(function() return dt:FindRow(template) end)
        local name = row and call(function() return row.StaticData.Name:ToString() end)
        if name and name ~= '' then
            names[template] = name
            return name
        end
    end
    return '' -- not cached: looked up again next time
end

-- An item's name for the log ("Healkit Mk2"), or its template when the game has none.
function G.itemName(template)
    local n = displayName(template)
    return n ~= '' and n or tostring(template)
end

local function stackOf(pawn, template, id)
    if stacks[template] then return stacks[template] end
    local s = A.stack
    local raw = N.call(s.lib, s.fn, { WorldContextObject = N.ptr(pawn), InEntityId = N.pack(id) })
    local n = raw and N.u8(raw, s.ret) == 0 and N.i32(raw, s.out + STACK_AT) or nil
    stacks[template] = (n and n > 0) and n or UNLIMITED
    return stacks[template]
end

-- The planner's catalog entry for a template, from one of its items: { name, tags, stack, size }, or nil.
function G.catalogEntry(pawn, template, id)
    local c = itemCache[id]
    if not c then return nil end
    return { name = displayName(template), tags = c.tags, stack = stackOf(pawn, template, id), size = c.size }
end

-- Stack limits can change (WPS Stacks' presets): forget them now and then.
-- The limits are read again every minute (main.lua): the game's own limit changes after loading. Right after it, the
-- limit is the game's default; WPS Stacks raises it a few minutes later, and until then the game refuses merges past
-- the default even onto bigger stacks made earlier (live 2026-11-29: 1341 + 35 Aluminum Ingots refused 30 s after
-- loading, merged fine once the limit read 2147483647).
function G.forgetStacks() stacks = {} end

-- A world was loaded (main.lua, from the game's LoadMap: going back to the main menu and continuing, or travelling).
-- The game hands out item ids again at every load (counting up from the same number), so an id remembered from the
-- last world names another item in this one (live 2026-11-29: after the user reloaded, remembered ids made armor read
-- as weapons and ammo as armor, and they were moved there; and the game refused every split and merge, given the old
-- items' database ids). Forgets what was learned about the last world's items, inventories, player and stack limits
-- (the game's defaults right after loading, WPS Stacks' later). Item names stay: they come from the item tables.
function G.forgetWorld()
    itemCache, invCache, stagingPaths, stacks = {}, {}, {}, {}
    G.forgetFuel()
end

-- ---- the base ----------------------------------------------------------------------------------------------------
-- The sorter's prompt lines (interaction classes, in order), and room for all of them before the game folds them into
-- its wheel. Its base, the Small Storage Container, would offer Use, Quick Deposit and Manage.
function G.setPrompts(actor, classes)
    local comp = call(function() return actor.m_InteractionsComponent end)
    local list = valid(comp) and call(function() return comp.m_InteractionList end)
    if not list then return false end
    for _, k in ipairs(classes) do if not valid(k) then return false end end
    local same = call(function() return list:GetArrayNum() end) == #classes
    if same then
        for i, k in ipairs(classes) do
            local cur = call(function() return list[i]:get() end) or call(function() return list[i] end)
            if not (valid(cur) and cur:GetAddress() == k:GetAddress()) then same = false break end
        end
    end
    if not same then
        list:Empty()
        for i, k in ipairs(classes) do list[i] = k end
    end
    if (call(function() return comp.m_MaxNumInteractionsWithoutWheel end) or 0) < #classes then
        call(function() comp.m_MaxNumInteractionsWithoutWheel = #classes end)
    end
    return true
end

-- The title is set by WiseCore's shared prompt_title.lua (Scripts/shared, found by NativeSharedFolder): it also redraws the prompt at
-- once when the title is on screen. With an older WiseCore the title is written as before and shows after a look away and back.
local titleLoaded, promptTitle = pcall(function() return dofile(NativeSharedFolder() .. '/prompt_title.lua') end)
if not titleLoaded then
    _G.print('[StorageSorter] a new title shows only after a look away and back: WiseCore\'s prompt_title.lua is not available (' .. tostring(promptTitle) .. '), update WiseCore\n')
end

-- The prompt's title (several lines allowed), set only when it changed.
function G.setHeader(actor, text)
    local comp = call(function() return actor.m_InteractionsComponent end)
    if not valid(comp) then return end
    if titleLoaded then return promptTitle.set(comp, text) end
    if call(function() return comp.m_InteractableDisplayName:ToString() end) ~= text then
        call(function() comp.m_InteractableDisplayName = FText(text) end)
    end
end

-- The name given in Manage, or '' when never renamed (the game keeps "##<row>" until then).
function G.customName(actor)
    local s = call(function() return actor.m_PlaceableDisplayCustomName:ToString() end) or ''
    if s:sub(1, 2) == '##' then return '' end
    return s
end

-- ---- looks: a character standing at the sorter ---------------------------------------------------------------------
-- A SkeletalMeshActor we spawn at the sorter (display only: never saved, made again whenever the sorter loads), with
-- no collision of its own (the sorter's box stays solid), playing a standing idle when its skeleton is the game's
-- human one. The sorter's own model is hidden meanwhile. FACE turns the character to look where the container's front
-- looks: 0, measured in game (at -90, the guess from the usual Unreal character setup, it stood 90 degrees off).
G.IDLE = '/Game/Dune/Animations/Humans/Common/NPC/Dialog/Body/A_Human_NpcDialogue_Confident_Idle.A_Human_NpcDialogue_Confident_Idle'
local FACE = 0

local function asset(path)
    local a = call(function() return LoadAsset(path) end)
    if valid(a) then return a end
    return nil
end

-- The sorter's own model (the container): shown, or hidden while a character stands there.
function G.showContainer(actor, on)
    local sm = call(function() return actor.SM_Base end)
    if valid(sm) then call(function() sm:SetVisibility(on, false) end) end
end

-- A character standing at the sorter (the actor's path), or nil.
function G.spawnLook(actor, meshPath)
    local mesh = asset(meshPath)
    local world = call(function() return actor:GetWorld() end)
    local l = call(function() return actor:K2_GetActorLocation() end)
    local r = call(function() return actor:K2_GetActorRotation() end)
    if not (mesh and valid(world) and l and r) then return nil end
    local a = call(function()
        return world:SpawnActor(StaticFindObject('/Script/Engine.SkeletalMeshActor'), { X = l.X, Y = l.Y, Z = l.Z },
            { Pitch = 0, Yaw = r.Yaw + FACE, Roll = 0 })
    end)
    local c = valid(a) and call(function() return a.SkeletalMeshComponent end)
    if not valid(c) then return nil end
    call(function() c:SetMobility(2) end)
    call(function() a:SetActorEnableCollision(false) end)
    local set = call(function() c:SetSkeletalMeshAsset(mesh) return true end) or call(function() c:SetSkeletalMesh(mesh, true) return true end)
    if not set then
        call(function() a:K2_DestroyActor() end)
        return nil
    end
    local idle = asset(G.IDLE)
    local skeleton = call(function() return mesh.Skeleton end)
    local wanted = idle and call(function() return idle.Skeleton end)
    if valid(skeleton) and valid(wanted) and skeleton:GetAddress() == wanted:GetAddress() then
        call(function() c:PlayAnimation(idle, true) end)
    end
    return pathOf(a)
end

function G.removeLook(path)
    local a = find(path)
    if a then call(function() a:K2_DestroyActor() end) end
end

function G.exists(path) return find(path) ~= nil end

-- A placed piece's position (x, y, z), or nil.
function G.position(actor)
    local l = call(function() return actor:K2_GetActorLocation() end)
    if not l then return nil end
    return l.X, l.Y, l.Z
end

-- The placed sorters: { { actor, totem } } (totem nil for one built outside any base: it sorts nothing). Hidden ones
-- are left out: choosing a piece in the build menu makes a hidden copy at the world's origin (no base, no owner).
local function rowOf(a) return call(function() return a.m_BuildingType.Name:ToString() end) end

-- Whether an actor is a placed-or-previewed sorter (its class and row).
function G.isSorter(a)
    return valid(a) and call(function() return a:GetClass():GetFName():ToString() end) == G.SORTER_CLASS
        and rowOf(a) == G.SORTER_ROW
end

-- The placed pieces of a row of ours: { { actor, totem, entity } } (see G.sorters).
local function placedPieces(row)
    local list = {}
    for _, a in ipairs(FindAllOf(G.SORTER_CLASS) or {}) do
        if valid(a) and rowOf(a) == row and not call(function() return a.m_bIsHologram end)
            and not call(function() return a.bHidden end) then
            local totem = call(function() return a.m_TotemOwnerEntityId.m_Id end)
            local entity = call(function() return a.EntityId.m_Id end)
            -- a placed piece has an entity (and a totem in a base); the copies the game makes have neither (six stood at
            -- the map's origin after the user moved the sorter, 2026-11-28)
            if (totem and totem ~= 0) or (entity and entity ~= 0) then
                list[#list + 1] = { actor = a, totem = (totem and totem ~= 0) and totem or nil,
                    entity = (entity and entity ~= 0) and entity or nil }
            end
        end
    end
    return list
end

function G.sorters() return placedPieces(G.SORTER_ROW) end

-- Whether an actor is a placed-or-previewed Vehicle Service Crane (its class and row).
function G.isCrane(a)
    return valid(a) and call(function() return a:GetClass():GetFName():ToString() end) == G.SORTER_CLASS
        and rowOf(a) == G.CRANE_ROW
end

-- ---- the Vehicle Service Crane (WiseCore/pieces.lua: WC_VehicleCrane) ------------------------------------------------
-- The piece's own model is the MotorCrane's base, at 0.75 of its size. Its arm, its claws and three props are added to
-- that model at run time, as components attached to it (relative, so they follow it and share its scale), and added
-- again by the scan after every load: components are not saved (as the Elevator's buttons). The layout was found by
-- eye with the user, 2026-12-08: offsets in the mesh frame (unscaled), the crane's +X toward the player; the props'
-- (x, y) are where the middle of the mesh's bounds goes, in real cm in the crane's frame, turn in degrees from its +X.
G.CRANE_ROW = 'WC_VehicleCrane'
local CRANE_SCALE = 0.75
-- The meshes are named here by their asset names; their paths are written once, in WiseCore/pieces.lua's `previewMeshes` (WiseCore loads
-- them at the main menu so the build preview's ghosts draw), and found from there (craneMeshPath).
local CRANE_PARTS = {
    { mesh = 'SM_Env_Prop_Neut_MotorCrane_Actuator_01', at = { -8.27, -4.34, 226.67 } },
    { mesh = 'SM_Env_Prop_Neut_MotorCrane_Claws_01', at = { -508.27, 18.66, 336.67 } },
}
local CRANE_PROPS = {
    { mesh = 'SM_Env_Props_Neut_Tools_Mechanical_Sets_01_c', x = 260, y = 200, turn = -135 },
    { mesh = 'SM_Env_Props_Neut_Tools_Mechanical_Sets_01_d', x = -214.91, y = 186.88, turn = 40 },
    { mesh = 'SM_MTX_Env_Prop_Neut_DesertMechanicSet_Toolbox', x = -183.12, y = -188.59, turn = 0 },
}
local CRANE_MARK = CRANE_PARTS[1].mesh -- the arm: where it is, the crane is whole
local CRANE_FOOT = 1 -- the model's own height over the piece's pivot (WiseCore/pieces.lua: model.location z)
local IDENTITY = { Translation = { X = 0, Y = 0, Z = 0 }, Rotation = { X = 0, Y = 0, Z = 0, W = 1 }, Scale3D = { X = 1, Y = 1, Z = 1 } }

function G.cranes() return placedPieces(G.CRANE_ROW) end

-- One component added to the crane's model: a mesh at `at` (the model's frame), turned `yaw`, at `scale` of the model's, solid
-- with the model's own collision profile (every part has collision shapes of its own: boxes and convex hulls, read live
-- 2026-12-08; the user wanted every part solid, not only the base).
local function craneComponent(actor, model, mesh, at, yaw, scale)
    local cls = StaticFindObject('/Script/Engine.StaticMeshComponent')
    local c = valid(cls) and call(function() return actor:AddComponentByClass(cls, true, IDENTITY, false) end) or nil
    if not valid(c) then return nil end
    call(function() c:K2_AttachToComponent(model, NAME_None, 0, 0, 0, false) end) -- keep relative: `at` is in the model's frame
    call(function() c:K2_SetRelativeLocationAndRotation({ X = at[1], Y = at[2], Z = at[3] }, { Pitch = 0, Yaw = yaw, Roll = 0 }, false, {}, false) end)
    call(function() c:SetRelativeScale3D({ X = scale, Y = scale, Z = scale }) end)
    call(function() c:SetStaticMesh(mesh) end)
    local profile = call(function() return model:GetCollisionProfileName() end)
    call(function() c:SetCollisionProfileName(profile or FName('PlaceableStructure'), true) end)
    call(function() c:SetCollisionEnabled(3) end) -- QueryAndPhysics
    return c
end

local craneLayout, craneMeshes, craneMeshesWhy
local function craneMeshPath(name)
    if not craneMeshes then
        craneMeshes = {}
        local chunk, why = loadfile(DIR:match('^(.*)/[^/]+$') .. '/WiseCore/pieces.lua', 't', { setting = function(_, default) return default end })
        local ok, pieces = pcall(chunk or function() error(why, 0) end)
        if not ok or type(pieces) ~= 'table' then craneMeshesWhy = 'WiseCore/pieces.lua could not be read: ' .. tostring(ok and pieces or why or pieces) end
        for _, piece in ipairs(ok and type(pieces) == 'table' and pieces or {}) do
            if piece.row == G.CRANE_ROW then
                for _, path in ipairs(piece.previewMeshes or {}) do
                    local meshName = path:match('%.([^.]+)$')
                    craneMeshes[meshName] = craneMeshes[meshName] == nil and path or false -- two meshes of one name: neither
                end
            end
        end
    end
    if craneMeshes[name] then return craneMeshes[name] end
    return nil, craneMeshesWhy or (name .. ' is not (once) in the crane\'s previewMeshes in WiseCore/pieces.lua')
end

-- The crane's extra parts laid out in the model's frame: { mesh (a path), at = { x, y, z }, yaw, scale (a multiple of the model's own) } each,
-- the props first and the arm (the mark) last. A placed crane's components (fitCrane) and the build preview's ghosts (cranepreview.lua)
-- both come from it, so the preview is the crane. A prop's place comes from its mesh's bounds, so the meshes are loaded to read them;
-- nil and why when one cannot be (tried again at the next call). Only numbers are kept.
function G.craneLayout()
    if craneLayout then return craneLayout end
    local list = {}
    for _, prop in ipairs(CRANE_PROPS) do
        local path, pathWhy = craneMeshPath(prop.mesh)
        if not path then return nil, pathWhy end
        local mesh = asset(path)
        local box = valid(mesh) and call(function()
            local b = mesh:GetBoundingBox()
            return { b.Min.X, b.Max.X, b.Min.Y, b.Max.Y, b.Min.Z }
        end)
        if not (box and box[1] and box[2] and box[3] and box[4] and box[5]) then return nil, path .. ' did not load' end
        local x0, x1, y0, y1, z0 = box[1], box[2], box[3], box[4], box[5]
        local cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
        local r = math.rad(prop.turn)
        local px = prop.x - (math.cos(r) * cx - math.sin(r) * cy) -- the mesh's pivot, real cm, so its bounds' middle is at (x, y)
        local py = prop.y - (math.sin(r) * cx + math.cos(r) * cy)
        local z = -z0 - CRANE_FOOT                                -- its foot on the piece's floor
        list[#list + 1] = { mesh = path, at = { px / CRANE_SCALE, py / CRANE_SCALE, z / CRANE_SCALE }, yaw = prop.turn, scale = 1 / CRANE_SCALE }
    end
    for i = #CRANE_PARTS, 1, -1 do
        local path, pathWhy = craneMeshPath(CRANE_PARTS[i].mesh)
        if not path then return nil, pathWhy end
        list[#list + 1] = { mesh = path, at = CRANE_PARTS[i].at, yaw = 0, scale = 1 }
    end
    craneLayout = list
    return list
end

-- Adds the arm, the claws and the props to a placed crane, unless the arm is there. True when it added them; false when it did not
-- (and why, when something is wrong: a mesh that did not load).
function G.fitCrane(actor)
    local model = call(function() return actor.SM_Base end)
    if not valid(model) then return false end
    for _, c in ipairs(call(function() return actor:K2_GetComponentsByClass(StaticFindObject('/Script/Engine.StaticMeshComponent')) end) or {}) do
        local comp = call(function() return c:get() end)
        local m = valid(comp) and call(function() return comp.StaticMesh end)
        if valid(m) and call(function() return m:GetFName():ToString() end) == CRANE_MARK then return false end
    end
    local layout, why = G.craneLayout()
    if not layout then return false, why end
    local meshes = {}
    for i, part in ipairs(layout) do
        meshes[i] = asset(part.mesh)
        if not meshes[i] then return false, part.mesh .. ' did not load' end
    end
    -- the props first, the arm (the mark) last: what was added is taken away again when one part fails, so the next scan
    -- does not add the props twice
    local added = {}
    for i, part in ipairs(layout) do
        local c = craneComponent(actor, model, meshes[i], part.at, part.yaw, part.scale)
        if not c then
            for _, done in ipairs(added) do call(function() done:K2_DestroyComponent(done) end) end
            return false
        end
        added[#added + 1] = c
    end
    return true
end

-- ---- the specialized storages' rules ------------------------------------------------------------------------------
-- What a specialized storage takes is the game's own data: DT_ItemTableContainerItems, a row per placeable (read live
-- 2026-12-07; the test is UGameItemUtils', see plan.lua's M.accepts). A rule: { label, items = { [template] = true },
-- tags = { tag, ... }, invert }.
local RULES_PATH = '/Game/Dune/Systems/Items/DT_ItemTableContainerItems.DT_ItemTableContainerItems'
local RULES_RETRY_S = 30
local rules = {} -- specialized row -> its rule, once read
local rulesTriedAt = -math.huge

-- A row's rule of the data table dt, read whole, or nil: a part of a rule would let in too much or too little. (A
-- set's ForEach callback gets the element first, an array's the index and then the element: live 2026-12-07.)
function G.readRule(dt, row)
    return call(function()
        local stats = dt:FindRow(row).ContainerItemStats
        local rule = { label = G.SPECIALIZED_ROWS[row], items = {}, tags = {}, invert = stats.bInvertListLogic == true }
        stats.AllowedItems:ForEach(function(a, b) rule.items[(b or a):get().Name:ToString()] = true end)
        stats.AllowedTags.GameplayTags:ForEach(function(a, b)
            rule.tags[#rule.tags + 1] = (b or a):get().TagName:ToString()
        end)
        if next(rule.items) == nil and #rule.tags == 0 then return nil end -- nothing read: not a rule
        return rule
    end)
end

-- The rule of a specialized storage's row, or nil while the game's table can't be read (looked for again every
-- RULES_RETRY_S: it may not be loaded yet, and LoadAsset fetches it).
local function specializedRule(row)
    if rules[row] then return rules[row] end
    if os.time() - rulesTriedAt < RULES_RETRY_S then return nil end
    rulesTriedAt = os.time()
    local dt = find(RULES_PATH) or asset(RULES_PATH)
    if dt then
        for r in pairs(G.SPECIALIZED_ROWS) do rules[r] = rules[r] or G.readRule(dt, r) end
    end
    return rules[row]
end

-- Is the name the player's own: it matches no item a player can hold and no category (plan.isLabel)? Worked out with the
-- item tables' names alone, remembered for the names it was worked out for.
local ownContext, ownNames
local function isOwnName(name)
    if name == '' then return false end
    local names = G.itemNames()
    if #names == 0 then return false end -- the tables are not read yet: nothing is known about names, so no chest is set apart
    if names ~= ownNames then ownContext, ownNames = plan.context(nil, names), names end
    return plan.isLabel(name, ownContext)
end

-- The base's storages: { id (inventory path), inv, kind ('storage' | 'output'), row, label, name (plan.special), slots, volume,
-- specialized (the rule, for a specialized storage) }, and how many specialized ones were left out because the game's rule
-- for them could not be read (without it nothing is known about what they take: they are left alone).
-- The Blacklist and Trash chests (Scripts/lists.lua) are left out, unless withLists: nothing but the lists' own code may
-- treat them as storage (sorting into them, gathering them into a terminal, bringing items into them or borrowing from them
-- would change the lists). With withLists each has `list` = 'black' | 'trash'. `totem` may be a set of bases ({ [console entity id] =
-- true }) instead of one: every storage of those, in one scan; each record then has `base`.
-- Every record has `own` = true when the storage's name is the player's own (a label like "Misc") or a Dump (the sorter empties
-- it and puts nothing in it): the sorter never fills a Dump or the player's own and never empties the player's own, so nothing
-- that picks a place to put things (the Terminal's way home, building, corpses, the vehicle service's parking) may pick it,
-- whatever it holds or has room for (the user, 2026-12-13: "chests with names that are not items or categories should be left
-- alone"). Putting a stack back where it came from is not picking a place.
function G.storages(totem, withLists)
    local list, unread = {}, 0
    local function inBase(owner)
        if type(totem) == 'table' then return owner ~= nil and totem[owner] == true end
        return owner == totem
    end
    for _, a in ipairs(FindAllOf('DunePlaceableBase') or {}) do
        if valid(a) then
            local row = call(function() return a.m_BuildingType.Name:ToString() end)
            local kind = row and ((G.STORAGE_ROWS[row] and 'storage') or (G.OUTPUT_ROWS[row] and 'output'))
            local rule = G.SPECIALIZED_ROWS[row] and specializedRule(row)
            local owner = kind and call(function() return a.m_TotemOwnerEntityId.m_Id end)
            local here = kind and not call(function() return a.m_bIsHologram end) and inBase(owner)
            if here and G.SPECIALIZED_ROWS[row] and not rule then
                unread = unread + 1
            elseif here then
                local comp = call(function()
                    if kind == 'storage' then return a.m_ContainerInventoryComponent end
                    return a.m_OutcomeInventoryComponent
                end)
                if kind == 'output' and not valid(comp) and row == 'Recycler_Placeable' then
                    -- the Recycler has no output inventory: its one inventory (its container, 25 slots) is what it
                    -- gives out; what it recycles comes straight from the player's inventory (the user, 2026-11-29).
                    -- No other machine falls back to it: its container could be what the machine works from.
                    comp = call(function() return a.m_ContainerInventoryComponent end)
                end
                local inv = valid(comp) and call(function() return comp.m_Inventory end)
                if valid(inv) then
                    local name = call(function() return a.m_PlaceableDisplayCustomName:ToString() end) or ''
                    -- never renamed ('##<row>'), or named just its own kind ("Medium Storage Container"): unnamed
                    local label = G.STORAGE_ROWS[row] or G.OUTPUT_ROWS[row]
                    if name:sub(1, 2) == '##' or plan.isKind(G.itemNames().language, name, label) then name = '' end
                    if name ~= '' then label = '"' .. name .. '"' end
                    name = plan.special(G.itemNames().language, name)
                    local listKind = kind == 'storage' and lists.kind(name) or nil
                    if withLists or not listKind then
                        list[#list + 1] = { id = pathOf(inv), inv = inv, kind = kind, row = row,
                            label = label, name = name, slots = call(function() return inv.m_InitialMaxItemCount end) or 0,
                            volume = call(function() return inv.m_MaxItemVolume end) or 0, specialized = rule, list = listKind, base = owner,
                            own = (kind == 'storage' and not listKind and isOwnName(name)) or nil }
                    end
                end
            end
        end
    end
    table.sort(list, function(x, y) return x.id < y.id end)
    return list, unread
end

-- ---- messages ----------------------------------------------------------------------------------------------------
-- Shows text on screen as a Communinet message: the game's in-world message feed, the one its storm warnings use (rows
-- of DT_CommuninetMessages on the WeatherChannel). The row DACNotification's text is just its argument ("{0}"), so it
-- shows any text, line breaks included (verified with the user, 2026-11-29). The service messages, toasts and HUD
-- notifications showed nothing from Lua in single-player. True if it was sent.
function G.showMessage(text)
    local comm = FindFirstOf('CommuninetComponent') -- on the player's state
    if not valid(comm) then return false end
    return call(function()
        comm:ClientCommuninetMessage({ Name = FName('DACNotification') }, { Name = FName('WeatherChannel') }, {}, os.time(),
            {}, { text })
        return true
    end) == true
end

-- ---- moving ------------------------------------------------------------------------------------------------------
-- One of the player's own inventories, by the end of its path (exactly: sub-inventories' names start the same way),
-- or nil.
local function owned(pawn, name)
    local inv = find(stagingPaths[name])
    if inv then return inv end
    local mine = pawn:GetFName():ToString()
    for _, i in ipairs(FindAllOf('ItemInventory') or {}) do
        local full = valid(i) and i:GetFullName()
        if full and full:find(mine, 1, true) and full:sub(-#name - 1) == '.' .. name then
            stagingPaths[name] = pathOf(i)
            return i
        end
    end
    return nil
end

-- The staging inventory: the first of STAGING the player has. Returns the inventory and its STAGING entry.
local function staging(pawn)
    for _, st in ipairs(STAGING) do
        local inv = owned(pawn, st.name)
        if inv then return inv, st end
    end
    return nil
end

-- A stack left in the dedicated staging inventory (a merge whose last step failed) is sorted like an output's: the
-- storage record to add to the base's list, or nil when it is empty (or only the backpack is available).
function G.leftovers(pawn)
    local inv, st = staging(pawn)
    if not (inv and st.dedicated) then return nil end
    local items = G.items(pawn, inv)
    if not items or #items == 0 then return nil end
    return { id = pathOf(inv), inv = inv, kind = 'output', row = 'staging', label = st.label, name = '',
        slots = call(function() return inv.m_InitialMaxItemCount end) or 0, volume = 0 }
end

-- What one pass needs to move stacks: the player, their action handler, the staging inventory, and the move command's
-- object
-- (in a plain CheatManager inside the player controller, as its GetWorld and error messages expect; never installed
-- or initialised, and nothing keeps them: the garbage collector frees them). nil and a reason if something is missing.
function G.context(pc, pawn)
    local ctx = { pc = pc, pawn = pawn, handler = FindFirstOf('PlayerActionSystemHandler') }
    ctx.staging, ctx.stagingEntry = staging(pawn)
    if not valid(ctx.handler) then return nil, 'no action handler' end
    local cmClass, moverClass = find('/Script/Engine.CheatManager'), find(SCRIPT .. 'InventoryCheatManager')
    local cm = cmClass and StaticConstructObject(cmClass, pc)
    ctx.mover = valid(cm) and moverClass and StaticConstructObject(moverClass, cm) or nil
    if not valid(ctx.mover) then return nil, 'the move command could not be created' end
    return ctx
end

-- The world's InventoryVolumeMultiplier (its ServerCustomSettings: 10 on the user's world), looked up again every
-- minute. The game's own windows let a placed storage hold its m_MaxItemVolume times it ("750" chests held 2250, live
-- 2026-12-03), but the cheat move checks m_MaxItemVolume alone: a stack the player had put in a storage could not go
-- back into it (0.8.0's first Storage Terminal kept 306 stacks, stuck on 1016 filters of 5080 volume, more than any
-- "4000" container of their base).
local volumeMult, volumeMultAt = nil, -math.huge
local function volumeMultiplier()
    if os.time() - volumeMultAt < 60 and volumeMult then return volumeMult end
    local s = find(SCRIPT .. 'Default__UserServerCustomSettings')
    local m = s and call(function() return s.InventoryVolumeMultiplier end)
    volumeMult, volumeMultAt = (type(m) == 'number' and m > 0) and m or 1, os.time()
    return volumeMult
end

-- A placed storage's volume: its m_MaxItemVolume, and what the game lets it hold (times the world's multiplier); nil
-- for anything else (the player's own inventories, outputs, our pieces) and for the specialized storages, whose windows
-- are not known to apply the multiplier: they are counted at their own volume (it can leave room unused, never overfill).
local function volumes(inv)
    local comp = call(function() return inv:GetOuter() end)
    local actor = valid(comp) and call(function() return comp:GetOwner() end)
    local row = valid(actor) and rowOf(actor)
    if not (row and G.STORAGE_ROWS[row]) or G.SPECIALIZED_ROWS[row] then return nil end
    local nominal = call(function() return inv.m_MaxItemVolume end)
    if type(nominal) ~= 'number' or nominal <= 0 then return nil end
    return nominal, nominal * volumeMultiplier()
end

-- Moves stack id into inv (the game's own move, any inventory; -1: the game picks a free slot). Into a placed storage,
-- with the room the game's windows give it: its limit raised to that for the move, and put back right after.
local function move(ctx, id, inv, slot)
    local target = entityOf(inv)
    if not target then return false end
    local nominal, real = volumes(inv)
    local raise = real and real > nominal
    if raise then call(function() inv.m_MaxItemVolume = real end) end
    call(function() ctx.mover:InventoryMoveItem(id, target, slot or -1) end)
    if raise then call(function() inv.m_MaxItemVolume = nominal end) end
    return slotOf(inv, id) ~= nil
end

-- Whether stack it ({ id, template, count }) fits in storage s ({ inv, slots }): a free slot, and room by volume as
-- the game's windows count it (an unknown limit: the game decides).
function G.fits(pawn, s, it)
    local items = G.items(pawn, s.inv) or {}
    if #items >= (s.slots or 0) then return false end
    local nominal, real = volumes(s.inv)
    local cap = real or call(function() return s.inv.m_MaxItemVolume end)
    if type(cap) ~= 'number' or cap <= 0 then return true end
    local used = 0
    for _, x in ipairs(items) do
        local c = G.catalogEntry(pawn, x.template, x.id)
        used = used + x.count * (c and c.size or 0)
    end
    local c = G.catalogEntry(pawn, it.template, it.id)
    return used + it.count * (c and c.size or 0) <= cap
end

-- Joins `count` of item src onto item dst, both in inventory inv (one the player owns). True if the game did it.
local function join(ctx, inv, src, dst, count)
    local cls = find(SCRIPT .. 'InventoryActionJoinItems')
    local srcSlot, dstSlot = slotOf(inv, src), slotOf(inv, dst)
    local a, b = itemCache[src], itemCache[dst]
    if not (cls and srcSlot and dstSlot and a and b) then return false end
    if not joinOffsets then
        joinOffsets = {}
        cls:ForEachProperty(function(p) joinOffsets[p:GetFName():ToString()] = p:GetOffset_Internal() end)
    end
    local sum = checksumOf(inv)
    local act = StaticConstructObject(cls, ctx.handler)
    if not (sum and valid(act)) then return false end
    act.m_Instigator = ctx.pc
    act.m_SrcInventory, act.m_DstInventory = inv, inv
    act.m_SrcItemIndex, act.m_DstItemIndex, act.m_Quantity = srcSlot, dstSlot, count
    act.m_ItemAddReason = MERGE
    act.m_SrcInventoryChecksum, act.m_DstInventoryChecksum = sum, sum
    if not (N.write(act:GetAddress() + joinOffsets.m_SrcItemDatabaseId, a.db)
        and N.write(act:GetAddress() + joinOffsets.m_DstItemDatabaseId, b.db)) then return false end
    ctx.handler:ServerPerformAction({ m_ActionMessage = act })
    return checksumOf(inv) ~= sum and slotOf(inv, src) == nil
end

-- Splits `count` off item id into an empty slot of inventory inv (one the player owns, like the join). The new stack's
-- id, or nil if the game didn't do it. Verified live: research/route_test.lua split in the backpack, 2026-11-28.
local function split(ctx, inv, id, count)
    local cls = find(SCRIPT .. 'InventoryActionSplitItem')
    local srcSlot, dstSlot, a = slotOf(inv, id), emptySlot(inv), itemCache[id]
    if not (cls and srcSlot and dstSlot and a) then return nil end
    if not splitOffsets then
        splitOffsets = {}
        cls:ForEachProperty(function(p) splitOffsets[p:GetFName():ToString()] = p:GetOffset_Internal() end)
    end
    local sum = checksumOf(inv)
    local act = StaticConstructObject(cls, ctx.handler)
    if not (sum and valid(act) and splitOffsets.m_ItemDatabaseId) then return nil end
    act.m_Instigator = ctx.pc
    act.m_SrcInventory, act.m_DstInventory = inv, inv
    act.m_SrcIndex, act.m_DstIndex, act.m_Quantity = srcSlot, dstSlot, count
    act.m_ItemAddReason = SPLIT
    act.m_SrcInventoryChecksum, act.m_DstInventoryChecksum = sum, sum
    if not N.write(act:GetAddress() + splitOffsets.m_ItemDatabaseId, a.db) then return nil end -- m_NewItemDatabaseId: 0
    ctx.handler:ServerPerformAction({ m_ActionMessage = act })
    if checksumOf(inv) == sum then return nil end
    local new = (slotIds(inv) or {})[dstSlot]
    if not new or new == 0 or new == id then return nil end
    G.item(ctx.pawn, new) -- its data (database id), for the join
    return new
end

-- The merge-or-move steps, over operations (so tests can run them with fakes):
--   ops.items(inv) -> { { id, template, count } } | nil   ops.stack(template) -> most per slot
--   ops.move(id, inv) -> ok                                 ops.join(inv, src, dst, count) -> ok
--   ops.freeSlots(inv) -> n                                 ops.staging: an inventory the player owns, or nil
--   ops.stagingLabel: how to name it in messages ('your trading inventory')
-- Moves the whole stack `id` (`count` of `template`) into `to`: onto its own stack of the item when it has one with
-- room, else into a free slot. Returns ok and how ('merged', or 'moved' and why not merged). A failure leaves every
-- stack where it was, except a failed last step, which leaves the merged stack in the staging inventory.
-- mergeOnly: the stack is in `to` already (two stacks of one item in one storage): merged, or nothing is done.
function G.mergeOrMove(ops, id, template, count, to, mergeOnly)
    local onto
    for _, it in ipairs(ops.items(to) or {}) do
        if it.template == template and it.id ~= id and it.count + count <= ops.stack(template) then
            onto = it
            break
        end
    end
    if not onto then
        if mergeOnly then return false, 'not merged (no stack to merge onto)' end
        return ops.move(id, to), 'moved'
    end
    local bp = ops.staging
    if not (bp and ops.freeSlots(bp) >= 2) then
        if mergeOnly then return false, 'not merged (no two free slots to merge in)' end
        return ops.move(id, to), 'moved (no two free slots to merge in)'
    end
    if not ops.move(onto.id, bp) then return ops.move(id, to), 'moved (could not merge)' end
    if not ops.move(id, bp) then
        ops.move(onto.id, to)
        return ops.move(id, to), 'moved (could not merge)'
    end
    if not ops.join(bp, id, onto.id, count) then
        local back = ops.move(onto.id, to)
        return back and ops.move(id, to), 'moved (the game refused the merge)'
    end
    if not ops.move(onto.id, to) then return false, 'merged, but the stack stayed in ' .. (ops.stagingLabel or 'staging') end
    return true, 'merged'
end

-- The partial-move steps: `count` of stack `id` into `to` (the user, 2026-11-28: fill a storage to the brim before
-- the rest goes elsewhere). The player may split only in an inventory of their own, so: the stack into staging,
-- `count` split off there, the rest back to `from` (false: the stack is in staging already, and stays), then the
-- part onto `to`'s own stack of the item (joined in staging, as G.mergeOrMove does) or into a free slot. ops as for
-- G.mergeOrMove, plus ops.split(inv, id, count) -> the new stack's id | nil. Returns ok and how. On a failure, what
-- is left in staging is sorted next round (G.leftovers).
function G.splitMove(ops, id, template, count, from, to)
    local st, label = ops.staging, ops.stagingLabel or 'staging'
    if not st then return false, 'not split: no inventory of yours to split in' end
    if ops.freeSlots(st) < (from and 2 or 1) then return false, 'not split: no free slots in ' .. label end
    if from and not ops.move(id, st) then return false, 'not split: the stack could not be taken' end
    local part = ops.split(st, id, count)
    if from and not ops.move(id, from) then return false, 'the rest of the stack stayed in ' .. label end
    if not part then return false, 'not split: the game refused' end
    local onto
    for _, it in ipairs(ops.items(to) or {}) do
        if it.template == template and it.count + count <= ops.stack(template) then onto = it break end
    end
    if onto and ops.freeSlots(st) >= 1 and ops.move(onto.id, st) then
        if ops.join(st, part, onto.id, count) then
            if ops.move(onto.id, to) then return true, 'split and merged' end
            return false, 'split and merged, but the stack stayed in ' .. label
        end
        if not ops.move(onto.id, to) then return false, 'split, but the target\'s stack stayed in ' .. label end
    end
    if ops.move(part, to) then return true, onto and 'split and moved (not merged)' or 'split and moved' end
    return false, 'split, but the part stayed in ' .. label
end

-- The game's own operations, as G.mergeOrMove, G.splitMove and G.bring take them.
local function opsFor(ctx)
    return {
        items = function(inv) return G.items(ctx.pawn, inv) end,
        stack = function(t) return stacks[t] or UNLIMITED end,
        move = function(i, inv) return move(ctx, i, inv) end,
        join = function(inv, src, dst, n) return join(ctx, inv, src, dst, n) end,
        split = function(inv, i, n) return split(ctx, inv, i, n) end,
        freeSlots = freeSlots,
        staging = ctx.staging,
        stagingLabel = ctx.stagingEntry and ctx.stagingEntry.label,
    }
end
G.opsFor = opsFor

-- G.mergeOrMove (the whole stack; mergeOnly: onto another stack in `to`, where it is) or G.splitMove (part of it:
-- `from` is where the stack is) with the game's own operations.
function G.moveStack(ctx, id, template, count, to, from, mergeOnly)
    local ops = opsFor(ctx)
    if mergeOnly then
        local ok, how = G.mergeOrMove(ops, id, template, count, to, true)
        return ok and how == 'merged', how
    end
    if not from then return G.mergeOrMove(ops, id, template, count, to) end
    local inStaging = ctx.staging and from:GetAddress() == ctx.staging:GetAddress()
    return G.splitMove(ops, id, template, count, (not inStaging) and from, to)
end

-- ---- bringing a stack from another base (building with every base's storage: Scripts/supply.lua) -----------------
-- How many of the item an inventory holds.
local function heldIn(ops, inv, template)
    local n = 0
    for _, it in ipairs(ops.items(inv) or {}) do if it.template == template then n = n + it.count end end
    return n
end

-- Every stack in the staging inventory goes where the player can see it: the source stack's rest (srcId) home (where
-- it came from, `from`, else another storage of its base, `homes`), else into this base; any other stack into this
-- base (dests, in order), else the backpack (fallback), else into the source base. Only for the dedicated staging
-- inventory (the trading inventory: whatever is in it is ours). Returns how many stacks are still there (a Storage
-- Sorter sorts them, as G.leftovers).
function G.rescue(ops, srcId, from, dests, fallback, homes)
    local st = ops.staging
    if not st then return 0 end
    local left = 0
    local list = {}
    for i, it in ipairs(ops.items(st) or {}) do list[i] = it end -- a copy: the moves below change the cached list
    for _, it in ipairs(list) do
        local rest = srcId and it.id == srcId
        local order = {}
        local function home()
            if from then order[#order + 1] = from end
            for _, h in ipairs(homes or {}) do order[#order + 1] = h end
        end
        if rest then home() end
        for _, d in ipairs(dests or {}) do order[#order + 1] = d end
        if fallback then order[#order + 1] = fallback end
        if not rest then home() end
        local done = false
        for _, inv in ipairs(order) do
            if ops.move(it.id, inv) then done = true break end
        end
        if not done then left = left + 1 end
    end
    return left
end

-- Puts stack id (count of template, in the staging inventory) into storage d: onto d's own stack of the item when it
-- has room (joined in staging, as the sorter merges), else into a free slot. True, or false and the stack carrying the
-- amount now with its count (the joined stack, when it could not go back into d).
local function place(ops, id, template, count, d)
    local st = ops.staging
    local onto
    for _, it in ipairs(ops.items(d) or {}) do
        if it.template == template and it.id ~= id and it.count + count <= ops.stack(template) then
            onto = it
            break
        end
    end
    if onto and ops.freeSlots(st) >= 1 and ops.move(onto.id, st) then
        if ops.join(st, id, onto.id, count) then
            if ops.move(onto.id, d) then return true end
            return false, onto.id, onto.count + count -- joined, but no room for it in d: carried on to the next
        end
        ops.move(onto.id, d) -- not joined: d's own stack back (if refused, G.rescue puts it back in this base)
    end
    if ops.move(id, d) then return true end
    return false, id, count
end

-- Brings n of stack src = { id, template, count } from storage `from` (another base's) into this base: onto the item's
-- stack in the first of dests that takes it (else a free slot there), else into the backpack (fallback). The stack
-- goes through the staging inventory (the player's trading inventory), where a part is split off and the rest goes
-- home at once: where it was, else another storage of its base (homes). A storage can hold more than the game lets
-- back in (live 2026-12-03: a Medium Storage Container with 18001 Silicone and 2713 Duraluminum, 4242 volume of its
-- 4000, took nothing back once the Silicone was out; the user's sorter put it in another one), and the game's real
-- limits aren't readable (chests here hold 2170 in a "750" storage), so each place is tried in turn, and whatever a
-- refused step leaves in staging is put away (G.rescue). ops as for G.mergeOrMove.
-- Returns { got (how many arrived in this base: dests and the backpack, counted before and after, whatever the steps
-- did), to (where the part went; nil when G.rescue put it away), stuck (stacks left in staging), why (when nothing
-- arrived) }. Brought means: some arrived and nothing is stuck.
function G.bring(ops, src, n, from, dests, fallback, homes)
    local st = ops.staging
    if not st then return { got = 0, stuck = 0, why = 'no inventory of yours to split and merge in' } end
    local here = {}
    for _, d in ipairs(dests or {}) do here[#here + 1] = d end
    if fallback then here[#here + 1] = fallback end
    local function arrived()
        local total = 0
        for _, inv in ipairs(here) do total = total + heldIn(ops, inv, src.template) end
        return total
    end
    local stuck = G.rescue(ops, nil, nil, dests, fallback) -- left there before (a step refused last time): into this base
    if ops.freeSlots(st) < 3 then
        return { got = 0, stuck = stuck, why = 'no room in ' .. (ops.stagingLabel or 'staging') .. ' to split and merge' }
    end
    local before = arrived()
    if not ops.move(src.id, st) then return { got = 0, stuck = stuck, why = 'the stack could not be taken' } end
    local id, count, split = src.id, n, n < src.count
    local restInStaging = split
    if split then -- the part is split off in staging; the rest goes home at once (as the sorter's partial moves do)
        id = ops.split(st, src.id, n)
        if not id then
            return { got = 0, stuck = G.rescue(ops, src.id, from, dests, fallback, homes),
                why = 'the game refused to split it' }
        end
        for _, inv in ipairs({ from, table.unpack(homes or {}) }) do
            if ops.move(src.id, inv) then
                restInStaging = false
                break
            end
        end
    end
    local part, placed = id, nil
    for _, d in ipairs(dests or {}) do
        local ok, now, nowCount = place(ops, id, src.template, count, d)
        if ok then
            placed = d
            break
        end
        id, count = now, nowCount
    end
    if not placed and fallback and ops.move(id, fallback) then placed = fallback end
    if restInStaging and not placed and id == part then
        ops.join(st, part, src.id, n) -- it fits nowhere: back onto the rest of its stack (refused: G.rescue)
    end
    local left = G.rescue(ops, src.id, from, dests, fallback, homes) -- the rest home, anything else into this base
    local got = math.max(0, arrived() - before)
    return { got = got, to = placed, stuck = left, why = got == 0 and 'no room in this base or your backpack' or nil }
end

-- ---- collision: a box the size of the model ------------------------------------------------------------------------
-- The bin's canister has no collision traces hit (its "complex as simple" setting has nothing behind it): live
-- 2026-11-29, the construction tool aimed through the bin at what stood behind it, and line traces through it hit only
-- its interaction area (the sorter's container, by the same test, is hit). So each placed bin gets a box the size of
-- the canister, with the model's collision profile (PlaceableStructure: solid, and what the construction tool aims at),
-- as the Elevator does for its consoles, on the piece's root. Added components are not saved: main.lua adds the box
-- again after every load (it looks every second).
G.BIN_BOX = { at = { X = 0, Y = 0, Z = 69.8 }, extent = { X = 36, Y = 36, Z = 69.7 } } -- the canister
local IDENTITY = { Translation = { X = 0, Y = 0, Z = 0 }, Rotation = { X = 0, Y = 0, Z = 0, W = 1 },
    Scale3D = { X = 1, Y = 1, Z = 1 } }
local NO_TURN = { Pitch = 0, Yaw = 0, Roll = 0 }

-- Gives a placed piece its collision box (box = G.BIN_BOX) unless it has one. True when one was added.
function G.fitCollision(actor, box)
    local cls = find('/Script/Engine.BoxComponent')
    local root = call(function() return actor:K2_GetRootComponent() end)
    local model = call(function() return actor.SM_Base end)
    if not (cls and valid(root) and valid(model)) then return false end
    for _, e in ipairs(call(function() return actor:K2_GetComponentsByClass(cls) end) or {}) do
        local c = call(function() return e:get() end) or e
        local x = valid(c) and call(function() return c:GetUnscaledBoxExtent() end)
        if x and math.abs(x.X - box.extent.X) < 0.5 and math.abs(x.Y - box.extent.Y) < 0.5
            and math.abs(x.Z - box.extent.Z) < 0.5 then
            return false
        end
    end
    local c = call(function() return actor:AddComponentByClass(cls, true, IDENTITY, false) end)
    if not valid(c) then return false end
    call(function() c:K2_AttachToComponent(root, NAME_None, 0, 0, 0, false) end)
    call(function() c:K2_SetRelativeLocationAndRotation(box.at, NO_TURN, false, {}, false) end)
    call(function() c:SetBoxExtent(box.extent, true) end)
    local profile = call(function() return model:GetCollisionProfileName() end)
    call(function() c:SetCollisionProfileName(profile or FName('PlaceableStructure'), true) end)
    return true
end

-- ---- trash bins (Scripts/bin.lua has the rules) ------------------------------------------------------------------
G.BIN_CLASS = 'BP_SpiceSiloContainer_C' -- as sorters: the Small Storage Container's class, our row
G.BIN_ROW = 'WC_TrashBin'
G.BIN_NAME = 'Trash Bin'

-- An inventory's free volume and its maximum (InventoryVolumeTracker: max @56, used @60, floats), or nil.
function G.freeVolume(inv)
    local t = call(function() return inv.m_VolumeTracker end)
    if not valid(t) then return nil end
    local b = N.read(t:GetAddress() + 56, 8)
    if not b then return nil end
    local max, used = string.unpack('<ff', b)
    if not (max > 0 and max < 1e7 and used >= 0 and used <= max * 2) then return nil end -- not a tracker: unknown
    return max - used, max
end

-- A placed trash bin: { key (its inventory's path), path (the actor's), actor, inv, totem (nil outside a base), open (its
-- window is in use: m_PlayersInteracting, 0 -> 1 when the player opened a storage and back when they closed it, live
-- 2026-11-29), label }, or nil. Hidden copies (no entity, no base) are left out, as for sorters.
local function binRecord(a)
    if not valid(a) or call(function() return a.m_bIsHologram end) or call(function() return a.bHidden end) then return nil end
    if rowOf(a) ~= G.BIN_ROW then return nil end
    local totem = call(function() return a.m_TotemOwnerEntityId.m_Id end)
    local entity = call(function() return a.EntityId.m_Id end)
    local comp = call(function() return a.m_ContainerInventoryComponent end)
    local inv = valid(comp) and call(function() return comp.m_Inventory end)
    if not (((totem and totem ~= 0) or (entity and entity ~= 0)) and valid(inv)) then return nil end
    local name = G.customName(a)
    return { key = pathOf(inv), path = pathOf(a), actor = a, inv = inv, totem = (totem and totem ~= 0) and totem or nil,
        open = (call(function() return a.m_PlayersInteracting end) or 0) > 0, label = name ~= '' and name or G.BIN_NAME }
end

function G.bins()
    local list = {}
    for _, a in ipairs(FindAllOf(G.BIN_CLASS) or {}) do list[#list + 1] = binRecord(a) end
    return list
end

-- One bin again by its actor's path (a hash lookup: cheap enough for every bin tick), or nil if it is gone.
function G.binAt(path) return binRecord(find(path)) end

-- A placed Recycler: { key = path, path, actor, totem, x, y, z, on (switched on), out (its output), free (free output
-- slots), freeVolume, duration (seconds it works on a request) }, or nil. The build menu's hidden copy (no base) is left
-- out.
local function recyclerRecord(a)
    if not valid(a) or call(function() return a.m_bIsHologram end) or call(function() return a.bHidden end) then return nil end
    local totem = call(function() return a.m_TotemOwnerEntityId.m_Id end)
    local comp = call(function() return a.m_ContainerInventoryComponent end)
    local out = valid(comp) and call(function() return comp.m_Inventory end)
    local x, y, z = G.position(a)
    if not (totem and totem ~= 0 and valid(out) and x) then return nil end
    local path = pathOf(a)
    return { key = path, path = path, actor = a, totem = totem, x = x, y = y, z = z,
        on = call(function() return a:IsPlaceableOn() end) == true, out = out, free = freeSlots(out),
        freeVolume = G.freeVolume(out), duration = call(function() return a.m_RecyclingDurationInSec end) or 5 }
end

function G.recyclers()
    local list = {}
    for _, a in ipairs(FindAllOf('Recycler') or {}) do list[#list + 1] = recyclerRecord(a) end
    return list
end

function G.recyclerAt(path) return recyclerRecord(find(path)) end

-- The player's backpack (its main grid), or nil.
function G.backpack(pawn) return owned(pawn, 'BackpackInventory.BackpackInventory_Inner') end

-- The player's bank (500 slots, 30000 volume): the game neither pays building from it nor crafting (live 2026-12-13), and a
-- Quick Deposit does not read it, so what is set aside there is out of their reach. Or nil.
function G.bank(pawn) return owned(pawn, 'PlayerBankInventory.PlayerBankInventory_Inner') end

-- An inventory by the path G.storages gave as its id, or nil.
function G.inventoryAt(path) return find(path) end

-- Whether slot `slot` of inventory inv holds nothing (false when the inventory cannot be read).
function G.slotFree(inv, slot)
    local ids = slotIds(inv)
    return ids ~= nil and (ids[slot] or 0) == 0
end

-- Whether item id is in inventory inv; the inventory's free slots.
function G.holds(inv, id) return slotOf(inv, id) ~= nil end
G.freeSlots = freeSlots

-- Whether item id is in inventory inv: true or false, or nil when the inventory can't be read (which isn't "no").
function G.contains(inv, id)
    local ids = slotIds(inv)
    if not ids then return nil end
    for _, v in pairs(ids) do if v == id then return true end end
    return false
end

-- Moves a whole stack into inv with the game's server-side move (it picks a free slot, or the one given). True if it is there.
function G.move(ctx, id, inv, slot) return move(ctx, id, inv, slot) end

-- Asks a Recycler to recycle `count` of item id, which must be in the player's backpack: the request the Recycler
-- window sends ("Recycle Stack"), PlaceableActionRecycleItem (m_Placeable, m_ItemDatabaseId, m_Quantity), sent like
-- the join and split actions. Verified live 2026-11-29: the game recycles only from the backpack (not from the trading
-- inventory, not from a storage), and only for a player within a few metres of the Recycler (from 4.3 and 7.1 m; never
-- from 12 m or more, also with the player's and the Recycler's interaction distances raised for the request). It
-- doesn't answer: the stack is gone from the backpack once recycled. True if the request was sent.
function G.recycle(ctx, recycler, id, count)
    local cls = find(SCRIPT .. 'PlaceableActionRecycleItem')
    if not itemCache[id] then G.item(ctx.pawn, id) end
    local it = itemCache[id]
    if not (cls and it and valid(recycler)) then return false end
    if not recycleOffsets then
        recycleOffsets = {}
        cls:ForEachProperty(function(p) recycleOffsets[p:GetFName():ToString()] = p:GetOffset_Internal() end)
    end
    if not recycleOffsets.m_ItemDatabaseId then return false end
    local act = StaticConstructObject(cls, ctx.handler)
    if not valid(act) then return false end
    act.m_Instigator = ctx.pc
    act.m_Placeable = recycler
    act.m_Quantity = count
    if not N.write(act:GetAddress() + recycleOffsets.m_ItemDatabaseId, it.db) then return false end
    ctx.handler:ServerPerformAction({ m_ActionMessage = act })
    return true
end

-- ---- generators and deathstills (Scripts/feed.lua has the rules) --------------------------------------------------
-- A placed piece of the base (not a hologram, not one of the build menu's hidden copies: those have no entity).
local function placedIn(a, totem)
    return valid(a) and not call(function() return a.m_bIsHologram end) and not call(function() return a.bHidden end)
        and (call(function() return a.EntityId.m_Id end) or 0) ~= 0
        and call(function() return a.m_TotemOwnerEntityId.m_Id end) == totem
end

-- The base's machines whose row is in `rows` (feed.rows: row -> { label }): wind turbines, windtraps, generators,
-- cooling systems (found among every placed piece: not every one may be a FuelPoweredPlaceable). Their fuel is in a
-- plain inventory (m_ContainerInventoryComponent: 5 slots; 100 volume on a Directional
-- Wind Turbine, 25 on a Large Windtrap, live 2026-12-06), which the game's move fills like any storage, and the machine
-- sees it: its OnNonCircuitGeneratorItemAdded fired for our moves. Each { id (inventory path), inv, kind = 'machine',
-- row, label, name = '', slots, volume }.
function G.machines(totem, rows)
    local list = {}
    for _, a in ipairs(FindAllOf('DunePlaceableBase') or {}) do
        local row = valid(a) and rowOf(a)
        if row and rows[row] and placedIn(a, totem) then
            local comp = call(function() return a.m_ContainerInventoryComponent end)
            local inv = valid(comp) and call(function() return comp.m_Inventory end)
            if valid(inv) then
                local name = G.customName(a)
                list[#list + 1] = { id = pathOf(inv), inv = inv, kind = 'machine', row = row, name = '',
                    label = name ~= '' and ('"' .. name .. '"') or rows[row].label,
                    slots = call(function() return inv.m_InitialMaxItemCount end) or 0,
                    volume = call(function() return inv.m_MaxItemVolume end) or 0 }
            end
        end
    end
    table.sort(list, function(x, y) return x.id < y.id end)
    return list
end

-- EDeathstillState::Paused_WaterStorageFull's number (the enum's: Inactive 0, Paused_NoPower 1, Paused_WaterStorageFull
-- 2, Processing 3, live 2026-12-07), found by name once; false if the game has no such enum.
local waterFullState
local function deathstillWaterFull()
    if waterFullState == nil then
        waterFullState = false
        local e = find(SCRIPT .. 'EDeathstillState')
        if e then
            call(function()
                e:ForEachName(function(name, value)
                    if name:ToString():find('Paused_WaterStorageFull', 1, true) then waterFullState = value end
                end)
            end)
        end
    end
    return waterFullState
end

-- The base's deathstills (Fremen Deathstill and Advanced Fremen Deathstill: DeathstillPlaceable). They have no
-- inventory: one corpse at a time goes in (m_bIsCorpseDeposited) and is turned into water. While the base's water
-- storage is full the state is Paused_WaterStorageFull, with or without a corpse, and the game refuses a corpse
-- (all four of the user's, 2026-12-07: every 30 s of a session, a corpse out of storage and back). Each { key (path),
-- path, actor, deposited, waterFull, x, y, z }.
function G.deathstills(totem)
    local list = {}
    for _, a in ipairs(FindAllOf('DeathstillPlaceable') or {}) do
        if placedIn(a, totem) then
            local x, y, z = G.position(a)
            local path = pathOf(a)
            list[#list + 1] = { key = path, path = path, actor = a, x = x, y = y, z = z,
                deposited = call(function() return a.m_bIsCorpseDeposited end) ~= false,
                waterFull = call(function() return a.m_DeathstillState end) == deathstillWaterFull() }
        end
    end
    return list
end

-- Runs f() with the player's character standing next to `actor`, then puts it back where it was, in the same frame
-- (teleported, no sweep; nothing is drawn in between). Requests the game takes only from a player near the piece go
-- through from anywhere this way: a corpse deposit from 79 m (live 2026-12-06; refused from 33-50 m without it). Only
-- on foot: in a vehicle the controller's pawn is the vehicle (false, 'in a vehicle'). Returns true and f's result, or
-- false and why.
function G.withPlayerNear(ctx, actor, f)
    local char = call(function() return ctx.pc.Character end)
    if not (valid(char) and valid(ctx.pawn) and char:GetAddress() == ctx.pawn:GetAddress()) then return false, 'in a vehicle' end
    local home = call(function() return char:K2_GetActorLocation() end)
    local rot = call(function() return char:K2_GetActorRotation() end)
    local at = call(function() return actor:K2_GetActorLocation() end)
    if not (home and rot and at) then return false, 'no position' end
    local dx, dy = home.X - at.X, home.Y - at.Y
    local len = math.max(1, math.sqrt(dx * dx + dy * dy))
    -- 2 m from the piece, on the player's side, a metre up (the request takes it from 3 m)
    local spot = { X = at.X + dx / len * 200, Y = at.Y + dy / len * 200, Z = at.Z + 100 }
    if not call(function() return char:K2_SetActorLocation(spot, false, {}, true) end) then return false, 'could not move' end
    local ok, result = pcall(f)
    call(function() char:K2_SetActorLocation({ X = home.X, Y = home.Y, Z = home.Z }, false, {}, true) end)
    call(function() char:K2_SetActorRotation({ Pitch = rot.Pitch, Yaw = rot.Yaw, Roll = rot.Roll }, true) end)
    if not ok then return false, tostring(result) end
    return true, result
end

-- Puts the corpse in the player's backpack into a deathstill: the request its window's Deposit sends,
-- PlaceableActionDepositCorpse (m_Placeable, m_Instigator; no fields of its own), sent like the recycle request, with
-- the player next to the deathstill for it (G.withPlayerNear): the game takes it only from a player near it, as the
-- Recycler's request (refused silently from 33-50 m, taken at once from 3 m, and from 79 m this way; live
-- 2026-12-06). The game doesn't answer: the corpse is gone from the backpack and m_bIsCorpseDeposited is set once it
-- took it. True if it was sent, else false and why.
function G.depositCorpse(ctx, deathstill)
    local cls = find(SCRIPT .. 'PlaceableActionDepositCorpse')
    if not (cls and valid(deathstill)) then return false, 'no deposit request (has the game changed?)' end
    local act = StaticConstructObject(cls, ctx.handler)
    if not valid(act) then return false, 'no deposit request' end
    act.m_Instigator = ctx.pc
    act.m_Placeable = deathstill
    return G.withPlayerNear(ctx, deathstill, function() ctx.handler:ServerPerformAction({ m_ActionMessage = act }) end)
end

-- Whether a deathstill holds a corpse now.
function G.corpseDeposited(deathstill)
    return valid(deathstill) and call(function() return deathstill.m_bIsCorpseDeposited end) == true
end

-- A placed Trash Bin of the base, as a target for the round's moves: { id (inventory path), inv, kind = 'bin', label,
-- name = '', slots, volume, open, x, y, z }. Its size is its placeable row's (100 slots, 4000), checked by the game's
-- move as it is (a bin isn't one of the storages the game's windows enlarge).
function G.baseBins(totem)
    local list = {}
    for _, a in ipairs(FindAllOf(G.BIN_CLASS) or {}) do
        local b = binRecord(a)
        if b and b.totem == totem then
            local x, y, z = G.position(a)
            list[#list + 1] = { id = b.key, inv = b.inv, kind = 'bin', label = b.label, name = '', open = b.open,
                slots = call(function() return b.inv.m_InitialMaxItemCount end) or 0,
                volume = call(function() return b.inv.m_MaxItemVolume end) or 0, x = x, y = y, z = z }
        end
    end
    return list
end

-- ---- vehicles (Scripts/vehicles.lua has the rules) -----------------------------------------------------------------
-- Every vehicle with a cargo component: a pawn whose m_VehicleInventoryComponent is a real component (on other pawns
-- the field doesn't exist and reads as a placeholder that is not valid: check valid(), live 2026-12-02). Each:
-- { key (its entity id: a vehicle keeps it when the game unloads and remakes it), path, class, x, y, z, seated
-- (someone in a seat), attached (a Cargo Container hanging from a Carrier Ornithopter) }.
function G.vehicles()
    local list = {}
    for _, p in ipairs(FindAllOf('Pawn') or {}) do
        local comp = valid(p) and call(function() return p.m_VehicleInventoryComponent end)
        if comp and valid(comp) and call(function() return p.bHidden end) ~= true then
            local id = call(function() return p.EntityId.m_Id end)
            local l = call(function() return p:K2_GetActorLocation() end)
            if id and id ~= 0 and l then
                local seated = call(function() return p:GetSeatedCharacters() end)
                local parent = call(function() return p:GetAttachParentActor() end)
                list[#list + 1] = { key = tostring(id), path = pathOf(p), x = l.X, y = l.Y, z = l.Z,
                    class = call(function() return p:GetClass():GetFName():ToString() end) or '?',
                    seated = seated ~= nil and #seated > 0, attached = parent ~= nil and valid(parent) }
            end
        end
    end
    return list
end

-- A base's area: its totem's base-area boxes, one per claimed plot (53.8 m squares, 230 m tall on the user's base:
-- twice the totem's GetLandClaimRadius, 2690 cm; the game's OnBaseAreaOverlap), as vehicles.inside takes them. The
-- totem is the placeable whose entity id is the base's; its smaller boxes (none seen) are not areas.
local AREA_MIN_CM = 1000 -- half size: a box this big or bigger is a plot
local totemPaths = {}
function G.baseArea(totem)
    local t = find(totemPaths[totem])
    if not t then
        for _, a in ipairs(FindAllOf('DunePlaceableBase') or {}) do
            if valid(a) and call(function() return a.EntityId.m_Id end) == totem then
                t, totemPaths[totem] = a, pathOf(a)
                break
            end
        end
    end
    local boxes = {}
    local boxClass = find('/Script/Engine.BoxComponent')
    if not (t and boxClass) then return boxes end
    for _, e in ipairs(call(function() return t:K2_GetComponentsByClass(boxClass) end) or {}) do
        local c = call(function() return e:get() end)
        if valid(c) then
            local ext = call(function() return c.BoxExtent end)
            local sc = call(function() return c:K2_GetComponentScale() end)
            local l = call(function() return c:K2_GetComponentLocation() end)
            local yaw = call(function() return c:K2_GetComponentRotation().Yaw end)
            local ex = ext and sc and ext.X * sc.X
            if ex and l and yaw and ex >= AREA_MIN_CM then
                boxes[#boxes + 1] = { x = l.X, y = l.Y, z = l.Z, yaw = yaw, ex = ex, ey = ext.Y * sc.Y, ez = ext.Z * sc.Z }
            end
        end
    end
    return boxes
end

-- A parked vehicle's cargo as a storage record for the plan: an output (emptied, never filled), or nil if the vehicle
-- is gone, someone sat in it, it is carried, or it has no cargo inventory. Only the cargo: rockets are an inventory of
-- their own (m_AmmoInventories), never touched.
function G.vehicleCargo(path, label)
    local a = find(path)
    if not a then return nil end
    local seated = call(function() return a:GetSeatedCharacters() end)
    local parent = call(function() return a:GetAttachParentActor() end)
    if (seated ~= nil and #seated > 0) or (parent ~= nil and valid(parent)) then return nil end
    local comp = call(function() return a.m_VehicleInventoryComponent end)
    local inv = comp and valid(comp) and call(function() return comp.m_Inventory end)
    if not (inv and valid(inv)) then return nil end
    return { id = pathOf(inv), inv = inv, kind = 'output', row = 'vehicle', label = label, name = '',
        slots = call(function() return inv.m_InitialMaxItemCount end) or 0, volume = 0 }
end

-- ---- the vehicle service (Scripts/service.lua has the rules; Scripts/main.lua runs it) ---------------------------------
-- A parked vehicle's modules: { { uid, max (raw durability), rel (0..1), type } }, or nil when it is gone or unreadable.
-- Read live 2026-12-08: the vehicle's m_VehicleModules.m_Items, one record per module (UniqueID, MaxDurability,
-- RelativeDurability); a wrecked module reads 0.
function G.vehicleModules(path)
    local v = find(path)
    if not v then return nil end
    local items = call(function() return v.m_VehicleModules.m_Items end)
    local n = items and call(function() return items:GetArrayNum() end)
    if not n then return nil end
    local list = {}
    for i = 1, n do
        local m = call(function() return items[i] end)
        local uid = m and call(function() return m.UniqueID end)
        local max = m and call(function() return m.MaxDurability end)
        local rel = m and call(function() return m.RelativeDurability end)
        if type(uid) == 'number' and type(max) == 'number' and type(rel) == 'number' then
            list[#list + 1] = { uid = uid, max = max, rel = rel, type = call(function() return m.ModuleType end) }
        end
    end
    return list
end

-- The name of a vehicle's part (its row in the game's module tables, such as TankFire_6), by its UniqueID, or nil.
local function partName(v, uid)
    local items = call(function() return v.m_VehicleModules.m_Items end)
    for i = 1, items and call(function() return items:GetArrayNum() end) or 0 do
        if call(function() return items[i].UniqueID end) == uid then
            return call(function() return v:GetModuleIdFromModuleRowIndex(items[i].ModuleRowIdx).Name:ToString() end)
        end
    end
    return nil
end

-- The ammunition inventory of a parked vehicle's gun as { inv, gun (the name of the part, nil when it can't be read) }, or nil
-- when the vehicle has no gun: the inventory comes and goes with it. A component named AmmoInventory_<n> (the number differs per
-- vehicle: 300, 427, 428) of the class VehicleModuleInventory: m_Inventory is the magazine (one slot, no volume limit; live
-- 2026-12-08), m_VehicleModuleUniqueId the gun's UniqueID (live 2026-12-23).
function G.vehicleAmmo(path)
    local v = find(path)
    if not v then return nil end
    for _, e in ipairs(call(function() return v:K2_GetComponentsByClass(StaticFindObject('/Script/Engine.ActorComponent')) end) or {}) do
        local c = call(function() return e:get() end)
        if valid(c) and (call(function() return c:GetFName():ToString() end) or ''):find('^AmmoInventory_') then
            local inv = call(function() return c.m_Inventory end)
            if valid(inv) then return { inv = inv, gun = partName(v, call(function() return c.m_VehicleModuleUniqueId end)) } end
        end
    end
    return nil
end

-- Sets modules' durability on a PARKED vehicle with the game's own setter (DuneCheatManager:SetVehicleModuleRelativeDurability:
-- the one that is saved: a raw write to the module record is lost at the next save, live 2026-12-08). It acts on the
-- controller's pawn, which is the vehicle while its player sits in it, so the pawn is the vehicle for these calls and
-- is put back at once, in this very call (the game thread: no tick between). `sets`: { { uid, rel } }. The player must be
-- on foot (their pawn is the character), and nobody in the vehicle. The setter applies on the next tick: read it back
-- then. A module that was wrecked (0) is announced as repaired, for the vehicle's looks and HUD. True, or false and why.
local cheatManager
local function restorePawn(pc, pawn)
    for _ = 1, 2 do
        call(function() pc.Pawn = pawn end)
        local back = call(function() return pc:K2_GetPawn() end)
        if valid(back) and back:GetAddress() == pawn:GetAddress() then return true end
    end
    call(function() pc:Possess(pawn) end)
    local back = call(function() return pc:K2_GetPawn() end)
    return valid(back) and back:GetAddress() == pawn:GetAddress()
end

-- Whether durability can be set on the parked vehicle now: the vehicle (and the cheat manager, made once), or nil and why.
function G.redirectReady(pc, pawn, path)
    local v = find(path)
    if not v then return nil, 'the vehicle is gone' end
    local now = call(function() return pc:K2_GetPawn() end)
    if not (valid(now) and valid(pawn) and now:GetAddress() == pawn:GetAddress()
        and (call(function() return pawn:GetClass():GetFName():ToString() end) or ''):find('PlayerCharacter', 1, true)) then
        return nil, 'the player is not on foot'
    end
    local seated = call(function() return v:GetSeatedCharacters() end)
    if seated and #seated > 0 then return nil, 'someone sits in it' end
    if not valid(cheatManager) then
        local cls = find(SCRIPT .. 'DuneCheatManager')
        cheatManager = valid(cls) and call(function() return StaticConstructObject(cls, pc) end) or nil
        if not valid(cheatManager) then return nil, 'no cheat manager' end
    end
    return v
end

function G.setDurabilities(pc, pawn, path, sets, wrecked)
    local v, why = G.redirectReady(pc, pawn, path)
    if not v then return false, why end
    local swapped = call(function() pc.Pawn = v return true end)
    local failed
    if swapped then
        for _, set in ipairs(sets) do
            if not call(function() cheatManager:SetVehicleModuleRelativeDurability(set.uid, set.rel) return true end) then failed = set.uid end
        end
    end
    if not restorePawn(pc, pawn) then error('the player\'s pawn could not be put back after a repair', 0) end
    if not swapped then return false, 'the pawn could not be set' end
    for _, set in ipairs(sets) do
        if wrecked and wrecked[set.uid] then call(function() v:MulticastOnVehicleModuleRepaired(set.uid, set.rel) end) end
    end
    if failed then return false, 'the game refused module ' .. tostring(failed) end
    return true
end

-- Deletes `qty` of stack `it` ({ id, slot, count }) straight out of storage inventory `inv`, as the game's own delete
-- (InventoryActionDeleteItem, reason Repair). The server allows it on an inventory the player owns or has open, so the
-- owner actor's Role byte is 1 (simulated proxy: the access check's shortcut) for the one call and put back at once.
-- Verified live 2026-12-08 on a Medium Storage Container (1 Fuel Cell). True if the content changed.
local deleteOffsets, roleAt
function G.deleteItem(ctx, pawn, inv, it, qty)
    local cls = find(SCRIPT .. 'InventoryActionDeleteItem')
    local data = G.item(pawn, it.id)
    local sum = checksumOf(inv)
    if not (cls and data and sum and qty > 0 and qty <= it.count) then return false end
    if not deleteOffsets then
        deleteOffsets = {}
        cls:ForEachProperty(function(p) deleteOffsets[p:GetFName():ToString()] = p:GetOffset_Internal() end)
    end
    if not roleAt then
        local actorClass = find('/Script/Engine.Actor')
        if valid(actorClass) then actorClass:ForEachProperty(function(p) if p:GetFName():ToString() == 'Role' then roleAt = p:GetOffset_Internal() end end) end
    end
    local owner = call(function() return inv.m_OwningComponent:GetOwner() end)
    if not (roleAt and valid(owner) and deleteOffsets.m_ItemDatabaseId) then return false end
    local act = StaticConstructObject(cls, ctx.handler)
    if not valid(act) then return false end
    act.m_Instigator = ctx.pc
    act.m_Inventory = inv
    act.m_ItemIndex = it.slot
    act.m_Quantity = qty
    act.m_ItemAddReason = 15 -- Repair
    act.m_InventoryChecksum = sum
    if not N.write(act:GetAddress() + deleteOffsets.m_ItemDatabaseId, data.db) then return false end
    local at = owner:GetAddress() + roleAt
    local original = N.read(at, 1)
    if not original then return false end
    N.write(at, string.char(1))
    local sent = pcall(function() ctx.handler:ServerPerformAction({ m_ActionMessage = act }) end)
    N.write(at, original)
    return sent and checksumOf(inv) ~= sum
end

-- ---- fuel: the refuel of the vehicle service (Scripts/refuel.lua is the machine, these are its hands) -------------------
-- The game's refuel (DunePlayerController:ServerRefuelVehicle) takes the cell with the least fuel from the player's backpack and
-- empties it into the vehicle; live 2026-12-08 (bike, thopter, treadwheel; see the memory notes). Everything here finds its
-- objects again by path on every call: a session lasts many ticks and the garbage collector frees what nothing keeps.
local fuelRead      -- the per-item fuel component's accessor: { lib, fn, ret, at }
local fuelLast = {} -- cell id -> the last amount read (a read that fails while the cell is still there answers with this)
local refuelSaid    -- what the game said about the last refuel: { relative = 0..1 }

function G.forgetFuel() fuelLast, refuelSaid = {}, nil end

-- A fuel cell's amount and capacity now, or nil (unreadable; and gone: the game deletes a cell it emptied).
local function cellRead(pawn, id)
    if not fuelRead then
        local lib = find(SCRIPT .. 'Default__FuelContainerComponent_BlueprintAcessLibrary')
        local fn = find(SCRIPT .. 'FuelContainerComponent_BlueprintAcessLibrary:FglGetFuelContainerComponent')
        if not (lib and fn) then return nil end
        local params = N.params(fn)
        fuelRead = { lib = lib, fn = fn, ret = params.ReturnValue.offset, at = params.OutFuelContainerComponent.offset + 48 }
    end
    local raw = N.call(fuelRead.lib, fuelRead.fn, { WorldContextObject = N.ptr(pawn), InEntityId = N.pack(id) })
    if not raw or N.u8(raw, fuelRead.ret) ~= 0 then return nil end
    local amount, capacity = N.f32(raw, fuelRead.at), N.f32(raw, fuelRead.at + 4)
    if amount ~= amount or amount < 0 then return nil end
    return amount, capacity
end
function G.cellAmount(pawn, id) return (cellRead(pawn, id)) end

-- The vehicle fuel cells of an inventory ({ id, template, amount, slot }), by slot: nil if the inventory or one of its cells
-- cannot be read (a cell left out would be a cell not looked after).
local function fuelCellsIn(pawn, inv, templates)
    local items = G.items(pawn, inv)
    if not items then return nil end
    local out = {}
    for _, it in ipairs(items) do
        if templates[it.template] then
            local a = cellRead(pawn, it.id)
            if not a then return nil end
            out[#out + 1] = { id = it.id, template = it.template, amount = a, slot = it.slot }
        end
    end
    return out
end

-- The fuel cells in a base's storages ('storage' records only: not outputs, machines or bins): { id, template, amount, store
-- (the storage's path) }. A cell that cannot be read is left out: it is not used.
function G.baseFuelCells(pawn, records, templates)
    local out = {}
    for _, r in ipairs(records) do
        if r.kind == 'storage' and valid(r.inv) then
            for _, it in ipairs(G.items(pawn, r.inv) or {}) do
                if templates[it.template] then
                    local a = cellRead(pawn, it.id)
                    if a and a > 0 then out[#out + 1] = { id = it.id, template = it.template, amount = a, store = r.id } end
                end
            end
        end
    end
    return out
end

-- Whether the player is on foot: their controller's character is the pawn it controls. (Seated, the controller's Character is a
-- null object: methods are never called on it before it is checked.)
function G.onFoot(pc, pawn)
    local char = call(function() return pc.Character end)
    return valid(char) and valid(pawn) and char:GetAddress() == pawn:GetAddress()
end

-- While the player sits in a vehicle: the vehicle's path and its fuel as a fraction (0..1), read from the status widget the game
-- shows (the same number for a bike and a thopter, live 2026-12-08); nil on foot or when it is not readable.
function G.seatedFuel()
    local pc, pawn = G.player()
    if not pc or G.onFoot(pc, pawn) then return nil end
    local fraction
    for _, w in ipairs(FindAllOf('PlayerStatusWidget') or {}) do
        if valid(w) and not w:GetFName():ToString():find('^Default__') and call(function() return w:IsVisible() end) == true then
            local f = call(function() return w.m_CachedCurrentFuelPercentage end)
            if type(f) == 'number' then fraction = f end
        end
    end
    if not fraction then return nil end
    return pathOf(pawn), fraction
end

-- What the game says when a refuel call ends: the vehicle's relative fuel after the cell was used up (1.0 = full). Hooked once.
function G.hookRefuel()
    local ok, err = pcall(RegisterHook, SCRIPT .. 'DunePlayerCharacter:ClientOnPartialVehicleRefuelFinished', function(self, rel)
        local v
        pcall(function() v = rel:get() end)
        if type(v) == 'number' then refuelSaid = { relative = v } end
    end)
    return ok, err
end

-- The ops of a refuel session (Scripts/refuel.lua), for one tick. env: { pc, pawn, ctx (fresh), vehicle (the actor's path),
-- templates (the cell templates, as a set), journal (function(list) -> done), base (the base's storage records, only for the
-- tick that begins a session or recovers), cells (the base's cells, from G.baseFuelCells), fallbacks (function() -> the paths of
-- the storages a cell may go back to when its own is full) }. nil and why if the player's backpack cannot be found.
function G.fuelOps(env)
    local pawn, ctx = env.pawn, env.ctx
    local bag = G.backpack(pawn)
    if not bag then return nil, 'your backpack was not found' end
    local ops, parkInv = {}, nil
    local function slotFree(slot)
        local ids, n = slotIds(bag)
        if not ids or not slot then return false end
        if slot < n then return ids[slot] == 0 end
        return slot < (call(function() return bag.m_InitialMaxItemCount end) or 0)
    end
    function ops.own() return fuelCellsIn(pawn, bag, env.templates) end
    ops.bagCells = ops.own
    function ops.parkRoom()
        local best, room = nil, 0
        for _, r in ipairs(env.base or {}) do
            if r.kind == 'storage' and not r.specialized and not r.own and valid(r.inv) then
                local free = freeSlots(r.inv)
                if free > room then best, room = r, free end
            end
        end
        parkInv = best and best.inv
        return room
    end
    function ops.park(c) return parkInv ~= nil and valid(parkInv) and move(ctx, c.id, parkInv) end
    function ops.unpark(c)
        if G.contains(bag, c.id) then return true end
        if slotFree(c.slot) and move(ctx, c.id, bag, c.slot) then return true end
        return move(ctx, c.id, bag)
    end
    function ops.stored() return G.baseFuelCells(pawn, env.base or {}, env.templates) end
    function ops.cells() return env.cells or {} end
    function ops.stage(c)
        local from = find(c.store)
        if not (from and G.contains(from, c.id) == true) then return false end
        if not move(ctx, c.id, bag) then return false end
        fuelLast[c.id] = c.amount
        return true
    end
    function ops.unstage(c)
        local paths = { c.store }
        if G.contains(bag, c.id) == false then return true end
        for round = 1, 2 do
            for _, path in ipairs(paths) do
                local to = find(path)
                if to and move(ctx, c.id, to) then return true end
            end
            if round == 1 then paths = env.fallbacks and env.fallbacks() or {} end
        end
        return false
    end
    function ops.amount(id)
        local a = cellRead(pawn, id)
        if a then fuelLast[id] = a return a end
        if G.contains(bag, id) == false then fuelLast[id] = nil return nil end
        return fuelLast[id]
    end
    function ops.send()
        local v = find(env.vehicle)
        if not v then return false, 'the vehicle is gone' end
        local seated = call(function() return v:GetSeatedCharacters() end)
        if seated ~= nil and #seated > 0 then return false, 'someone sits in it' end
        local done, why = G.withPlayerNear(ctx, v, function() env.pc:ServerRefuelVehicle(v) return true end)
        if not done then return false, why end
        return true
    end
    function ops.signal() local said = refuelSaid refuelSaid = nil return said end
    ops.journal = env.journal
    ops.now = os.time
    return ops
end

-- ---- building with every base's storage (Scripts/supply.lua has the rules) -----------------------------------------
-- Read live 2026-12-03 at the user's second base, 2.7 km from the first: every base's storages and items read from
-- anywhere (53 storages, 292 stacks, none unreadable), so their stacks can be brought with the same moves as sorting.
local BUILD_TABLES = { -- a selected piece's row: structures, then placeables
    '/Game/Dune/Systems/Building/Data/CDT_BuildingData.CDT_BuildingData',
    '/Game/Dune/Systems/Building/Data/CDT_PlaceableData.CDT_PlaceableData',
}
local GROUP_TABLE = '/Game/Dune/Systems/Building/Data/CDT_BuildableGroupData.CDT_BuildableGroupData'
-- The world's settings (its SOLO/ServerCustomSettings.ini): BuildingCostMultiplier read 0.2 live, as the file says.
local SETTINGS = SCRIPT .. 'Default__UserServerCustomSettings'
local PERMISSIONS = SCRIPT .. 'Default__BaseManagementPermissionUtils'

-- Class defaults (Default__...), which the engine never frees: found once. NOT data tables: see liveTable. A miss (not loaded yet) costs tens of ms, so it
-- is looked for again at most every 10 s.
local permanent, missed = {}, {}
local function fixed(path)
    local o = permanent[path]
    if o then return o end
    if missed[path] and os.clock() - missed[path] < 10 then return nil end
    o = find(path)
    if o then permanent[path] = o else missed[path] = os.clock() end
    return o
end

-- A data table is found again each time it is used, never kept: a world load (a trip to another map) replaces the game's tables and frees the old
-- ones (WiseCore's looks() found that out), and a lookup in a freed table crashes the game. That was the crash of 2026-12-12 06:15, a minute after
-- a trip, on picking a piece: G.piece looked its row up in a table kept from before the trip. The callers keep what they read per row, so this
-- runs once per new row. A new address is logged once (it proves a table was replaced). A miss is not retried for 10 s, as in fixed.
local tableAt = {}
local function liveTable(path)
    if missed[path] and os.clock() - missed[path] < 10 then return nil end
    local o = find(path)
    if not o then missed[path] = os.clock() return nil end
    local at = call(function() return tostring(o:GetAddress()) end)
    if at then
        if tableAt[path] and tableAt[path] ~= at then
            _G.print(string.format('[StorageSorter] the game\'s table %s is another object now (%s, was %s): looked up again\n', path:match('[^/]+$') or path, at, tableAt[path]))
        end
        tableAt[path] = at
    end
    return o
end

-- The piece the player has picked to build, and where the game takes its materials from: { pc, pawn, row, mode
-- (BuildingSystemBrushHandler.m_BuildingMode: 0 structures, 1 placeables), totem (the base's console entity id),
-- inventories (what the game counts: its resources handler's subscription, which follows the build component's
-- m_ConnectedTotem: the backpack, hotbar, equipment, the console's own inventory and the base's chests, live
-- 2026-12-03), handler }; nil while no piece is out, or its preview isn't inside a base the player builds from
-- (outside a claim the game counts the backpack only, and so does this: nothing is brought there).
-- The piece the player has picked and the base its preview is in: { pc, pawn, bc (build component), bh (brush handler), row,
-- totem (the console), id (its entity id) }, or nil.
local function pickedPiece()
    local pc, pawn = G.player()
    if not pawn then return nil end
    local bc = call(function() return pawn.m_DuneBuildSystemComponent end)
    if not valid(bc) then return nil end
    local bh = call(function() return bc.m_BrushHandler end)
    local brush = valid(bh) and call(function() return bh.m_BuildableBrush end)
    if not valid(brush) then return nil end
    local row = call(function() return brush.m_BuildableType.Name:ToString() end)
    if not row or row == '' or row == 'None' then return nil end
    local totem = call(function() return bc.m_ConnectedTotem end)
    local id = valid(totem) and call(function() return totem.EntityId.m_Id end)
    if not (id and id ~= 0) then return nil end
    return { pc = pc, pawn = pawn, bc = bc, bh = bh, row = row, totem = totem, id = id }
end

-- Only the base the player is building in (a piece picked, its preview in a base): cheaper than G.buildTarget, which also lists
-- the inventories the game pays from. nil when none.
function G.buildingBase()
    local p = pickedPiece()
    return p and p.id or nil
end

function G.buildTarget()
    local picked = pickedPiece()
    if not picked then return nil end
    local pc, pawn, bc, bh, row, totem, id = picked.pc, picked.pawn, picked.bc, picked.bh, picked.row, picked.totem, picked.id
    local rh = call(function() return bc.m_AvailableResourcesHandler end)
    local sub = valid(rh) and call(function() return rh.m_SubscribedResourcesTotem end)
    if not (valid(sub) and sub:GetAddress() == totem:GetAddress()) then return nil end -- the game hasn't caught up yet
    local list = {}
    call(function()
        rh.m_SubscribedResourcesInventories:ForEach(function(_, e)
            local inv = e:get()
            if valid(inv) then list[#list + 1] = inv end
        end)
    end)
    if #list == 0 then return nil end
    return { pc = pc, pawn = pawn, row = row, mode = call(function() return bh.m_BuildingMode end), totem = id,
        inventories = list, handler = rh }
end

-- A piece's name and its build table cost ({ template = amount }: its build group's, at its tier), cached by row (the
-- tables don't change while playing); nil when the row is unknown. The world's multiplier is G.costMultiplier.
local pieceCache = {}
function G.piece(row)
    local p = pieceCache[row]
    if p ~= nil then return p or nil end
    local r, tables = nil, 0
    for _, path in ipairs(BUILD_TABLES) do
        local dt = liveTable(path)
        if dt then
            tables = tables + 1
            r = call(function() return dt:FindRow(row) end)
            if r then break end
        end
    end
    local groups = liveTable(GROUP_TABLE)
    if not r then
        if tables == #BUILD_TABLES then pieceCache[row] = false end -- unknown for good; else tried again later
        return nil
    end
    if not groups then return nil end
    p = { name = call(function() return r.m_DisplayName:ToString() end) or row, base = {} }
    local group = call(function() return r.m_BuildableGroupType.Name:ToString() end)
    local tier = call(function() return r.m_BuildableTier.Name:ToString() end)
    local g = group and call(function() return groups:FindRow(group) end)
    if g and tier then
        pcall(function()
            g.m_BuildableTierData:ForEach(function(k, v)
                if k:get().Name:ToString() == tier then
                    v:get().m_PlacementCosts:ForEach(function(ik, iv) p.base[ik:get().Name:ToString()] = iv:get() end)
                end
            end)
        end)
    end
    pieceCache[row] = p
    return p
end

-- The world's BuildingCostMultiplier (1 when unreadable; 0 is read as 0: free building, 2026-12-12).
function G.costMultiplier()
    local s = fixed(SETTINGS)
    local m = s and call(function() return s.BuildingCostMultiplier end)
    return type(m) == 'number' and m >= 0 and m or 1
end

-- What the game counts for building, by item: { template = amount }, from G.buildTarget's inventories. An inventory
-- that can't be read this time counts as empty (at worst a little more is brought).
function G.counts(pawn, inventories)
    local have = {}
    for _, inv in ipairs(inventories) do
        for _, it in ipairs(G.items(pawn, inv) or {}) do have[it.template] = (have[it.template] or 0) + it.count end
    end
    return have
end

-- An item's display name (the item tables'), or its template when unknown.
function G.itemName(template)
    local n = displayName(template)
    return n ~= '' and n or template
end

-- This base's storages the game builds from (its chests and storage containers among the counted inventories), with
-- their items: where brought stacks go.
function G.buildStorages(pawn, totem, inventories)
    local counted = {}
    for _, inv in ipairs(inventories) do counted[inv:GetAddress()] = true end
    local list = {}
    for _, s in ipairs(G.storages(totem)) do
        if s.kind == 'storage' and counted[s.inv:GetAddress()] then
            s.items = G.items(pawn, s.inv)
            if s.items then list[#list + 1] = s end
        end
    end
    return list
end

-- The player's other bases, those whose land they may use: { { totem, name (the console's, '' if never renamed),
-- distance (m from the player), storages (chests and storage containers with their items; never outputs or trash
-- bins) } }.
function G.otherBases(pawn, here)
    local perm = fixed(PERMISSIONS)
    local px, py = G.position(pawn)
    local list = {}
    if not (perm and px) then return list end
    for _, t in ipairs(FindAllOf('DunePlaceableTotem') or {}) do
        if valid(t) and not call(function() return t.m_bIsHologram end) then
            local id = call(function() return t.EntityId.m_Id end)
            if id and id ~= 0 and id ~= here
                and call(function() return perm:IsActorAllowedToAccessLandclaimImmediate(t, pawn) end) == true then
                local x, y = G.position(t)
                local stores = {}
                for _, s in ipairs(G.storages(id)) do
                    if s.kind == 'storage' then
                        s.items = G.items(pawn, s.inv)
                        if s.items then stores[#stores + 1] = s end
                    end
                end
                local name = call(function() return t.m_PlaceableDisplayCustomName:ToString() end) or ''
                if name:sub(1, 2) == '##' then name = '' end
                list[#list + 1] = { totem = id, name = name, storages = stores,
                    distance = x and math.sqrt((x - px) ^ 2 + (y - py) ^ 2) / 100 or 0 }
            end
        end
    end
    return list
end

-- Asks the build menu for fresh amounts (the "Required Materials" counts), after bringing.
function G.refreshBuildCounts(target)
    call(function() target.handler:UpdateAvailableBuildingResources() end)
end

-- ---- crafting with every base's storage (Scripts/supply.lua) ---------------------------------------------------------
-- Read live 2026-12-03 at the user's new Advanced Survival Fabricator: a station's window is a CraftingPanel
-- (W_FabricatorPanel_C) with m_CraftingComponent (the station's ItemCraftingActorComponent) and m_RequiredResourcesPanel,
-- whose m_Title is what is crafted ("Healkit Mk6") and whose m_Slots in use (m_FilledContainer shown) read
-- m_NameText "Plant Fiber" / m_ValueText "10 (0)": the game's own need and count. The recipe comes from the game's
-- CraftingPanel:OnRecipeSelected (main.lua hooks it): DT_ItemsCraftingRecipes row, Recipe.IngredientsPerQuality[quality]
-- (no water there: the base's water pays it), times the world's CraftingCost (0.5: 20 Plant Fiber shown as 10, 5
-- Micro-sandwich Fabric as 3).
local RECIPES = '/Game/Dune/Systems/Crafting/DT_ItemsCraftingRecipes.DT_ItemsCraftingRecipes'

local function textOf(w)
    if not valid(w) then return nil end
    return call(function() return w:GetText():ToString() end)
end

-- "1,081 (2)" -> 1081, 2 (any digit grouping); "105" -> 105, nil.
function G.needHave(value)
    if type(value) ~= 'string' then return nil end
    local a, b = value:match('^(.-)%((.-)%)')
    local need = tonumber(((a or value):gsub('%D', '')))
    local have = b and tonumber((b:gsub('%D', ''))) or nil
    return need, have
end

-- Which CraftingPanel the mod may touch (2026-12-14). The game has several: a station's window; the personal crafting window (crafting without a
-- fabricator, in the player menu: its instigator and its m_CraftingComponent's owner are the player's own pawn, live 2026-12-14); and the panels of
-- windows being built or closed, which stay in memory, can read as visible and have no m_CraftingInstigator. The game's own redraw
-- (CraftingPanel:UpdateRequiredResourcesSection) reads that instigator, and it faulted on a null one when this mod called it (a reporter's crash
-- on moving between the player menu's tabs, EXCEPTION_ACCESS_VIOLATION reading 0x2fa4: the instigator is at +0x3d0 of the panel). The mod used to take
-- the first visible panel whose component's owner had a "totem": on the pawn, which has no such property, UE4SS returns a TrivialObject (userdata)
-- instead of nil, and that is not 0, so the personal window passed for a station of a base. Now a panel counts only when it is shown, has its
-- instigator, and its component belongs to a placeable of a base (a number there) and not to the player. Every other panel is left alone, and said
-- once in the log (the hidden ones, most of them, are not).
local refusedPanels = {}
local function refusePanel(panel, why)
    local at = call(function() return tostring(panel:GetAddress()) end) or '?'
    if refusedPanels[at .. '|' .. why] then return nil end
    refusedPanels[at .. '|' .. why] = true
    _G.print(string.format('[StorageSorter] crafting window left alone (%s): %s\n', why, call(function() return pathOf(panel) end) or at))
    return nil
end

local function sameObject(a, b)
    return valid(a) and valid(b) and call(function() return a:GetAddress() == b:GetAddress() end) == true
end

-- { panel, comp (its crafting component), station (the placeable), totem (the station's base: its console's entity id), rr (the panel's
-- required resources panel), pc, pawn } for a station's crafting window the mod may use, or nil. A hidden panel counts too when `hidden`
-- (an event of the panel itself, see G.hookPanel).
function G.stationPanel(panel, hidden)
    if not valid(panel) then return nil end
    if not hidden and call(function() return panel:IsVisible() end) ~= true then return nil end
    local instigator = call(function() return panel.m_CraftingInstigator end)
    if not valid(instigator) then return refusePanel(panel, 'it has no crafting instigator: not set up, or a closed window\'s') end
    local comp = call(function() return panel.m_CraftingComponent end)
    if not valid(comp) then return refusePanel(panel, 'it has no crafting component') end
    local pc, pawn = G.player()
    if not valid(pawn) then return nil end
    local station = call(function() return comp:GetOwner() end)
    local mine = call(function() return pawn.m_PersonalCraftingComponent end)
    if sameObject(comp, mine) or sameObject(station, pawn) then return refusePanel(panel, 'the personal crafting window') end
    if not valid(station) then return refusePanel(panel, 'its crafting component has no owner') end
    local totem = call(function() return station.m_TotemOwnerEntityId.m_Id end)
    if type(totem) ~= 'number' or totem == 0 then return refusePanel(panel, 'its station is not in a base') end -- (a missing property reads as userdata)
    local rr = call(function() return panel.m_RequiredResourcesPanel end)
    if not valid(rr) then return refusePanel(panel, 'it has no required resources panel') end
    return { panel = panel, comp = comp, station = station, totem = totem, rr = rr, pc = pc, pawn = pawn }
end

-- The station panel a hook's self is (the game's functions on the panel: its selections, its buttons), or nil: an event of the personal window, or of
-- a panel with no instigator, is none of the mod's business. Visible or not: a window's first selection can come before it shows.
function G.hookPanel(self)
    return G.stationPanel(call(function() return self:get() end), true)
end

-- The first station crafting window shown (see G.stationPanel), or nil.
local function openStation()
    for _, p in ipairs(FindAllOf('CraftingPanel') or {}) do
        local s = G.stationPanel(p)
        if s then return s end
    end
end

local function openPanel()
    local s = openStation()
    return s and s.panel
end

-- Only the base of the crafting window open at a station (cheaper than G.craftWindow), or nil.
function G.craftBase()
    local s = openStation()
    return s and s.totem
end

-- The crafting window open at a station of a base: { pc, pawn, totem (the station's base), title (what it crafts),
-- shown = { [ingredient's display name] = { need, have } } }, or nil (no window; the personal crafting window, which has no
-- station; a station outside any base).
function G.craftWindow()
    local s = openStation()
    if not s then return nil end
    local rr = s.rr
    local shown = {}
    call(function()
        rr.m_Slots:ForEach(function(_, e)
            local slot = e:get()
            local filled = valid(slot) and call(function() return slot.m_FilledContainer end)
            if valid(filled) and call(function() return filled:IsVisible() end) == true then
                local name = textOf(call(function() return slot.m_NameText end))
                local need, have = G.needHave(textOf(call(function() return slot.m_ValueText end)))
                if name and need then shown[name] = { need = need, have = have or 0 } end
            end
        end)
    end)
    return { pc = s.pc, pawn = s.pawn, totem = s.totem, title = G.craftTitle(textOf(call(function() return rr.m_Title end))),
        shown = shown, water = shown['Water'], comp = s.comp }
end

-- The crafted item's name in a window's title: a recipe making several adds their number ("Melange Spiced Liquor
-- [x5]", live 2026-12-03; 0.8.0's first build compared the whole title and brought nothing for those).
function G.craftTitle(text)
    return ((text or ''):gsub('%s*%[x%d+%]%s*$', ''))
end

-- A recipe at a quality: { outcome (its item's template), base = { template = the table's amount for one craft } },
-- or nil. Cached (the table doesn't change while playing).
local recipeCache = {}
function G.recipe(id, quality)
    local key = tostring(id) .. '#' .. tostring(quality)
    if recipeCache[key] ~= nil then return recipeCache[key] or nil end
    local dt = liveTable(RECIPES)
    if not dt then return nil end
    local row = call(function() return dt:FindRow(id) end)
    if not row then
        recipeCache[key] = false
        return nil
    end
    local r = { base = {} }
    call(function() row.Recipe.Outcome:ForEach(function(k) r.outcome = r.outcome or k:get().Name:ToString() end) end)
    call(function()
        row.Recipe.IngredientsPerQuality:ForEach(function(i, e)
            if i - 1 == quality then -- grades 0-5 at Lua indices 1-6 (MODDING-NOTES "SpiceVendor's augment grades")
                e:get().Ingredients:ForEach(function(k, v) r.base[k:get().Name:ToString()] = v:get().Amount end)
            end
        end)
    end)
    recipeCache[key] = r
    return r
end

-- The crafting window's counts (Scripts/craftcache.lua): the player's AvailableCraftingResourcesPlayerCacheSubsystem
-- holds them in a native map at +128 (found live 2026-12-03). The mod writes there what all the player's bases hold
-- for the shown recipe; the window's buttons follow (Craft Amount and Max enabled, live). The class's size must be the
-- one the layout was found in, else nothing is read or written (the window then shows the game's own counts).
local CraftCache = dofile(DIR .. '/craftcache.lua')
local CRAFT_CACHE = 'AvailableCraftingResourcesPlayerCacheSubsystem'

local subsystem -- { obj, at }: kept while the object is valid (looked up again in a new world); checked every frame
local function cacheAt()
    if subsystem and valid(subsystem.obj) then return subsystem.at end
    subsystem = nil
    local sub = FindFirstOf(CRAFT_CACHE)
    if not valid(sub) then return nil, 'no crafting cache' end
    local size = call(function() return N.size(sub:GetClass(), 'struct') end)
    if size ~= CraftCache.SUBSYSTEM_SIZE then return nil, 'the crafting cache is not as known (size ' .. tostring(size) .. ')' end
    subsystem = { obj = sub, at = sub:GetAddress() + CraftCache.MAP_AT }
    return subsystem.at
end

local cacheMem = { read = function(a, n) return N.read(a, n) end, write = function(a, b) return N.write(a, b) end }
-- The game's allocator, when the native bridge has it (StorageSorter 0.8's DLL; DevBridge gets it from there): the
-- window's map then grows to hold an ingredient this base has none of.
if type(NativeRealloc) == 'function' then
    cacheMem.realloc = function(address, size)
        local ok, r = pcall(NativeRealloc, address, size)
        return ok and r or nil
    end
end
local function cacheName(ci, number)
    local ok, text = pcall(NativeName, ci, number)
    return ok and text or nil
end
-- An item template's FName as 8 bytes (comparison index, number: FName keeps "X_12" as "X" with number 13), checked
-- by decoding it back; nil if the name isn't known.
local keys = {}
local function cacheKey(template)
    if keys[template] ~= nil then return keys[template] or nil end
    local base, digits = template:match('^(.-)_(%d+)$')
    local number = 0
    if base and base ~= '' and (digits == '0' or not digits:find('^0')) then number = tonumber(digits) + 1 else base = template end
    local ci = call(function() return FName(base):GetComparisonIndex() end)
    local k = (type(ci) == 'number' and ci > 0 and cacheName(ci, number) == template) and string.pack('<I4I4', ci, number) or false
    keys[template] = k
    return k or nil
end

-- What the window counts now, { [template] = count }, or nil and why.
function G.craftCacheCounts()
    local at, why = cacheAt()
    if not at then return nil, why end
    return CraftCache.read(cacheMem, cacheName, at)
end

-- Whether the window's counts are still counts (every frame while a crafting window is open: a few byte comparisons,
-- no names looked up). nil when not readable.
local lastWant, lastKeys, lastNonzero
function G.craftCountsMatch(counts)
    local at = cacheAt()
    if not at then return nil end
    if counts ~= lastWant then
        local k, nz = {}, 0
        for t, c in pairs(counts) do
            local key = cacheKey(t)
            if key then
                k[key] = c
                if c ~= 0 then nz = nz + 1 end
            end
        end
        lastWant, lastKeys, lastNonzero = counts, k, nz
    end
    return CraftCache.check(cacheMem, at, lastKeys, lastNonzero)
end

-- The window's count table as it is now, in one line of text (the log when it is refused: craftcache.lua), or nil.
function G.craftCacheDescribe()
    local at = cacheAt()
    if not at then return nil end
    return call(function() return CraftCache.describe(cacheMem, cacheName, at) end)
end

-- Makes the window count counts[template] for each; returns how many were written and the items it found no place for,
-- or nil and why.
function G.setCraftCounts(counts)
    local at, why = cacheAt()
    if not at then return nil, why end
    return CraftCache.apply(cacheMem, cacheName, cacheKey, at, counts)
end

-- Makes the open window re-read its counts: CraftingPanel:UpdateRequiredResourcesSection(true), which redraws the
-- ingredients, the Craft, Craft Amount and Max buttons and the "Insufficient resources" warning from the counts and
-- changes no selection (live 2026-12-03: a count set to 0 and back disabled and enabled all three).
function G.redrawCrafting()
    local panel = openPanel()
    if not panel then return false end
    return call(function()
        panel:UpdateRequiredResourcesSection(true)
        return true
    end) == true
end

-- Every ingredient of the open station's recipes ({ [template] = true }; their first grade, as the list judges them),
-- from the panel's m_RecipeGuiDataClientCache (43 recipes at the user's Advanced Survival Fabricator). Kept per station.
local stationSets = {}
function G.stationIngredients()
    local panel = openPanel()
    if not panel then return nil end
    local comp = call(function() return panel.m_CraftingComponent end)
    local key = valid(comp) and pathOf(comp) or nil
    if key and stationSets[key] then return stationSets[key] end
    local set = {}
    call(function()
        panel.m_RecipeGuiDataClientCache:ForEach(function(k)
            local r = G.recipe(k:get().Name:ToString(), 0)
            if r and r.base then
                local real = true
                for _, n in pairs(r.base) do if n >= 9999 then real = false end end -- a placeholder grade
                if real then for t in pairs(r.base) do set[t] = true end end
            end
        end)
    end)
    if key and next(set) then stationSets[key] = set end
    return set
end

-- Whether the open window's Craft button is enabled (the game's judgement with the counts set: off for a recipe it
-- blocks for another reason too, such as a unique schematic's charges, live 2026-12-03). nil without a window.
function G.craftAllowed()
    local panel = openPanel()
    local b = panel and call(function() return panel.m_ItemCraftOneButton end)
    if not valid(b) then return nil end
    return call(function() return b:GetIsEnabled() end)
end

-- Whether the craft amount box is open (the game's amount setter dialog, over a crafting window).
function G.craftAmountDialogOpen()
    if not openPanel() then return false end
    for _, w in ipairs(FindAllOf('W_MetaDialogAmountSetterContent_C') or {}) do
        if valid(w) and call(function() return w:IsVisible() end) == true then return true end
    end
    return false
end

-- Whether a station is idle (ItemCraftingActorComponent.m_CachedCraftingProcessState 0: read 0 when nothing was being
-- crafted, live 2026-12-03): comp, else the open window's. nil when neither is there.
function G.stationIdle(comp)
    if not valid(comp) then
        local panel = openPanel()
        comp = panel and call(function() return panel.m_CraftingComponent end)
    end
    if not valid(comp) then return nil end
    return call(function() return comp.m_CachedCraftingProcessState end) == 0
end

-- The recipe a window shows, from the window itself: among its station's recipes (the panel's
-- m_RecipeGuiDataClientCache, keyed by recipe id: 43 at the user's Advanced Survival Fabricator), the one whose item's
-- name is the title. For when no selection was seen (clicking the recipe already selected sends no event, live
-- 2026-12-03). { recipe, quality = 0 }, or nil. Cached by title per station.
local byTitle = {}
function G.recipeByTitle(title)
    local panel = openPanel()
    if not (panel and title and title ~= '') then return nil end
    local comp = call(function() return panel.m_CraftingComponent end)
    local station = valid(comp) and pathOf(comp) or '?'
    local key = station .. '|' .. title
    if byTitle[key] ~= nil then return byTitle[key] or nil end
    local found
    call(function()
        panel.m_RecipeGuiDataClientCache:ForEach(function(k)
            if found then return end
            local id = k:get().Name:ToString()
            local r = G.recipe(id, 0)
            if r and r.outcome and displayName(r.outcome) == title then found = { recipe = id, quality = 0 } end
        end)
    end)
    byTitle[key] = found or false
    return found
end

-- The world's CraftingCost multiplier (1 when unreadable; 0 is read as 0: free crafting).
function G.craftingMultiplier()
    local s = fixed(SETTINGS)
    local m = s and call(function() return s.CraftingCost end)
    return type(m) == 'number' and m >= 0 and m or 1
end

-- A base's storages (chests and storage containers) with their items.
function G.baseStorages(pawn, totem)
    local list = {}
    for _, s in ipairs(G.storages(totem)) do
        if s.kind == 'storage' then
            s.items = G.items(pawn, s.inv)
            if s.items then list[#list + 1] = s end
        end
    end
    return list
end

-- ---- the Storage Terminal (Scripts/terminal.lua has the rules) ---------------------------------------------------------
G.TERMINAL_ROW = 'WC_StorageTerminal' -- written into saves: never change it once terminals are placed

-- An inventory's entity id as hex (it lasts across loads: the key of a storage in terminal.txt), or nil.
function G.inventoryKey(inv)
    local e = valid(inv) and entityOf(inv)
    return e and string.format('%x', e) or nil
end

-- An item's database id as hex (it lasts across loads, unlike its entity id), or nil.
function G.itemDb(pawn, id)
    if not itemCache[id] then G.item(pawn, id) end
    local c = itemCache[id]
    return c and c.db and N.hex(c.db) or nil
end

-- The placed terminals: { key (its inventory's entity id), path, actor, inv, base (its console's entity id), open
-- (its window in use: m_PlayersInteracting), slots }. The build preview's copies (hologram, hidden, no entity) are
-- left out, as for sorters and bins.
function G.terminals()
    local list = {}
    for _, a in ipairs(FindAllOf(G.SORTER_CLASS) or {}) do
        if valid(a) and rowOf(a) == G.TERMINAL_ROW and not call(function() return a.m_bIsHologram end)
            and not call(function() return a.bHidden end) then
            local totem = call(function() return a.m_TotemOwnerEntityId.m_Id end)
            local entity = call(function() return a.EntityId.m_Id end)
            local comp = call(function() return a.m_ContainerInventoryComponent end)
            local inv = valid(comp) and call(function() return comp.m_Inventory end)
            local key = valid(inv) and G.inventoryKey(inv)
            if key and ((totem and totem ~= 0) or (entity and entity ~= 0)) then
                local name = G.customName(a)
                list[#list + 1] = { key = key, path = pathOf(a), actor = a, inv = inv, base = totem,
                    label = name ~= '' and name or 'Storage Terminal',
                    open = (call(function() return a.m_PlayersInteracting end) or 0) > 0,
                    slots = call(function() return inv.m_InitialMaxItemCount end) or 0 }
            end
        end
    end
    return list
end

-- The search box in the terminal's window (Scripts/searchbar.lua): what is typed in it (nil: no box to read just now; a
-- second value says why a window got none), whether the user is typing in it, and giving it the keyboard back.
local searchbar = dofile(DIR .. '/searchbar.lua')
local searchState = searchbar.new()
function G.query(term) return searchbar.query(searchState, term.path) end
function G.searchHasFocus(term) return searchbar.hasFocus(term.path) end
function G.searchFocus(term) return searchbar.focus(term.path) end

-- The bases the player may use (their land: the game's own check): { { id (console entity id), actor } }.
local function myBases(pawn)
    local perm = fixed(PERMISSIONS)
    local list = {}
    if not perm then return list end
    for _, t in ipairs(FindAllOf('DunePlaceableTotem') or {}) do
        if valid(t) and not call(function() return t.m_bIsHologram end) then
            local id = call(function() return t.EntityId.m_Id end)
            if id and id ~= 0 and call(function() return perm:IsActorAllowedToAccessLandclaimImmediate(t, pawn) end) == true then
                list[#list + 1] = { id = id, actor = t }
            end
        end
    end
    return list
end

-- Every storage (chests and storage containers) of every base the player may use, with its items: { key (its
-- inventory's entity id), base, inv, label, slots, items, ... (as G.storages) }.
function G.everyStorage(pawn)
    local list = {}
    for _, b in ipairs(myBases(pawn)) do
        for _, s in ipairs(G.storages(b.id)) do
            if s.kind == 'storage' then
                s.items, s.key, s.base = G.items(pawn, s.inv), G.inventoryKey(s.inv), b.id
                if s.items and s.key then list[#list + 1] = s end
            end
        end
    end
    return list
end

-- The Blacklist and Trash chests of every base the player may use (Scripts/lists.lua): { { list = 'black' | 'trash', base (its
-- console's entity id), key (its inventory's entity id), id (its inventory's path), inv, label, name, slots, items } }.
-- The second value is how many list chests could not be read this time (an item of theirs was not readable yet): the lists must not
-- shrink for that.
function G.listChests(pawn)
    local bases, chests, unread = {}, {}, 0
    for _, b in ipairs(myBases(pawn)) do bases[b.id] = true end
    if next(bases) == nil then return chests, unread end
    for _, s in ipairs(G.storages(bases, true)) do
        if s.list then
            s.items, s.key = G.items(pawn, s.inv), G.inventoryKey(s.inv)
            if s.items and s.key then chests[#chests + 1] = s else unread = unread + 1 end
        end
    end
    return chests, unread
end

-- ---- Quick Deposit on a Terminal or a Dump (Scripts/plan.lua M.deposit; main.lua serves it) ---------------------------
-- What a piece is, for a Quick Deposit tapped on it: { row, name (as given in Manage, but plan.special; '' when never renamed), totem (its
-- base's console entity id), id (its inventory's path, nil when it has none) }, or nil for a build preview, or a piece
-- outside any base.
function G.depositFacts(actor)
    if not valid(actor) or call(function() return actor.m_bIsHologram end) then return nil end
    local totem = call(function() return actor.m_TotemOwnerEntityId.m_Id end)
    if not totem or totem == 0 then return nil end
    local comp = call(function() return actor.m_ContainerInventoryComponent end)
    local inv = valid(comp) and call(function() return comp.m_Inventory end)
    return { row = rowOf(actor), name = plan.special(G.itemNames().language, G.customName(actor)), totem = totem, id = valid(inv) and pathOf(inv) or nil }
end

-- Whether the player may use the base with this console entity id (their land: the game's own check).
function G.mayUseBase(pawn, totem)
    for _, b in ipairs(myBases(pawn)) do
        if b.id == totem then return true end
    end
    return false
end

-- The player's backpack as a source for the planner: an output (emptied, never filled) named "your backpack", as
-- G.leftovers does for the trading inventory. Nil without a backpack.
function G.backpackSource(pawn)
    local inv = G.backpack(pawn)
    if not inv then return nil end
    return { id = pathOf(inv), inv = inv, kind = 'output', row = 'backpack', label = 'your backpack', name = '',
        slots = call(function() return inv.m_InitialMaxItemCount end) or 0, volume = 0 }
end

-- Totals by item of a list of storages ({ inv, items }).
local function totalsOf(storages)
    local t = {}
    for _, s in ipairs(storages) do
        for _, it in ipairs(s.items or {}) do t[it.template] = (t[it.template] or 0) + it.count end
    end
    return t
end
G.totalsOf = totalsOf

-- What the player's other bases hold, by item ({ [template] = count }), and their storages (G.otherBases).
function G.otherTotals(pawn, here)
    local all = {}
    local bases = G.otherBases(pawn, here)
    for _, b in ipairs(bases) do
        for _, s in ipairs(b.storages) do all[#all + 1] = s end
    end
    return totalsOf(all), bases
end

-- What crafting at a station of base `totem` counts, by item: the player's backpack and the base's storages (as the
-- game: 34 Melange Spiced Liquor in the backpack counted, 130 Healkits on the hotbar not, live 2026-12-03).
function G.craftCounts(pawn, totem)
    local have = {}
    local function add(items)
        for _, it in ipairs(items or {}) do have[it.template] = (have[it.template] or 0) + it.count end
    end
    local bp = G.backpack(pawn)
    if bp then add(G.items(pawn, bp)) end
    for _, s0 in ipairs(G.baseStorages(pawn, totem)) do add(s0.items) end
    return have
end

return G
