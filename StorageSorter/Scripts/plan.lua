-- Storage Sorter: which items to move where. Pure Lua (no game calls), so tests/plan_test.lua runs it with lua5.4.
--
-- A storage: { id, kind = 'output' | 'storage', name (as given in Manage; '' when never named, or named its own kind),
-- slots, volume, items = { { slot, template, count, id }, ... }, specialized (a specialized storage's rule, see M.accepts) }
-- (item id: the game's, passed on to the move). A storage named "Dump" is sorted like an output and never receives
-- anything.
-- The catalog: template -> { name (as the game shows it), tags = { 'Items.RawResources.Metal', ... }, stack (most per
-- slot), size (volume per unit) }. An item missing from the catalog is never moved.
-- names (optional): every item name in the game (game.lua itemNames), with names.schematic = { [name] = true }.
--
-- The user's rules (2026-11-28). A storage's name is read as keywords: a dot is a space (as is any mark but a hyphen or
-- apostrophe), and
-- a run of words that is an item's name, a category's name, or found together in item names is one keyword ("Power
-- Pack"; "Granite Basalt" is two). A keyword is:
--   - an item's name: that item only ("Fuel Cells" takes Fuel Cells, not Large Vehicle Fuel Cells). A size or grade in
--     front and a tier at the end don't count ("Healkit" takes Healkit Mk2, "Vehicle Fuel Cells" the small to large
--     ones, "Drillshot FK7" the Regis one), but a storage named with them wins ("Healkit Mk2"). Schematics are no item
--     names here (a hundred are named like the item: "Sandbike" is part of names, so it takes the sandbike parts).
--   - a category's name (M.CATEGORIES: the game's, and a few of the user's, like "Armor"): that category. A name that
--     is both an item's and a category's takes both ("Cutteray": the Cutteray and its tiers, and every cutteray).
--   - anything else: part of item names ("Iron" takes Iron Ore and Iron Ingots, "Knives" the Jolt-knife), and part of
--     category names ("Tools" takes every "... Tools" category, "Resources" the raw and refined ones).
-- The specialized storages (Ice and Blood: Ammunition Chest, Medical Storage Bin, Mineral Vault, Salvage Locker, Sand Silo,
-- Schematic Archive) come before all of this (the user, 2026-12-07): an item one of them can contain goes there, over
-- any name or category, and nothing else ever goes in. Their name doesn't matter, unless it is the player's own (a
-- label: left alone, like any storage's). What one can contain is the game's rule, read by game.lua (see M.accepts).
-- Where an item goes, best first:
--   1. a storage named after it, the one named with its tier first;
--   2. a storage whose name is part of its name: a longer part first, then the part found first in its name ("Iron"
--      over "Ingots" for an Iron Ingot), then a storage with that one keyword ("Iron" over "Granite Basalt Iron");
--   3. a storage named after its category, the most specific first ("Light Armor" over "Garments");
--   4. a storage whose name is part of its category's name ("Tools");
--   5. a storage with its default name: what fits nowhere above, and the excess.
-- Ties go to the storage holding more of it. Storages fill to the brim: when the best is full, the rest goes to the
-- next (the stack is split), down to the default ones.
-- A named storage keeps only what its name takes; anything else in it is sorted out. A name that takes nothing in the
-- game ("Misc", "Alfred") is the player's own: that storage is never filled nor emptied, by any part of the mod (game.lua marks
-- it `own`; the Terminal, building, corpses and Quick Deposit leave it out as a place to put things).
-- What a name can match is what a player can hold: the item tables also hold placeholder rows ("XX_Cut", "NA_...", "<MISSING STRING
-- TABLE ENTRY>", about 780) and quest items (tagged Items.Contract, 240: "Important Note for My Relief"), and those are no item
-- names here (the user, 2026-12-13: "My Stuff" counted as named because "my" is in that note). See M.isJunkName, M.QUEST_TAG.
-- Between storages, an item only moves to a storage that ranks strictly better for it, so nothing moves back and
-- forth; among default storages, the one holding more of it is better, so piles gather. Stacks of one item in one
-- storage are merged (the user, 2026-11-29: granite left beside granite).
local M = {}

-- ---- words -------------------------------------------------------------------------------------------------------
-- A text's words, lower case. Dots and any other mark split words like a space does (the game allows only . - ' in names).
-- A hyphen or an apostrophe inside a word keeps it whole: "Spice-infused" is one word,
-- so a storage named so takes spice-infused materials, not everything with "spice" in it (the user, 2026-11-28).
local function words(text)
    local list = {}
    for w in tostring(text or ''):lower():gsub("[^%w%-']+", ' '):gmatch('%S+') do
        w = w:gsub("^[%-']+", ''):gsub("[%-']+$", '')
        if w ~= '' then list[#list + 1] = w end
    end
    return list
end
M.words = words

-- A word's singular, roughly: batteries -> battery, ores -> ore, ingots -> ingot; glass stays glass. A few plurals in
-- -ves are listed: the game's own words in -ves are plain plurals (gloves, greaves, sleeves, grooves; read live).
local IRREGULAR = { knives = 'knife', halves = 'half', shelves = 'shelf' }
local function stem(w)
    if IRREGULAR[w] then return IRREGULAR[w] end
    if #w > 4 and w:sub(-3) == 'ies' then return w:sub(1, -4) .. 'y' end
    if #w > 3 and w:sub(-1) == 's' and w:sub(-2) ~= 'ss' then return w:sub(1, -2) end
    return w
end
local function same(a, b) return a == b or stem(a) == stem(b) end
M.sameWord = same

-- Words i..j as one stemmed text: what tells names apart ("Iron Ingots" and "iron ingot" are the same name).
local function key(list, i, j)
    local parts = {}
    for k = i or 1, j or #list do parts[#parts + 1] = stem(list[k]) end
    return table.concat(parts, ' ')
end

-- Where the phrase (a list of words) first appears in the words `text`: the index of its first word, or nil. A
-- one-word phrase also matches the last part of a hyphenated word (the user: "Knives" takes the Jolt-knife, while
-- "Spice" still doesn't take "Spice-infused").
local function find(text, phrase)
    for i = 1, #text - #phrase + 1 do
        local all = true
        for j = 1, #phrase do
            if not same(text[i + j - 1], phrase[j]) then all = false break end
        end
        if all then return i end
    end
    if #phrase == 1 then
        for i, w in ipairs(text) do
            local last = w:match('%-([^%-]+)$')
            if last and same(last, phrase[1]) then return i end
        end
    end
    return nil
end

-- ---- an item's name without its size, grade and tier ---------------------------------------------------------------
-- In front: sizes, and the grades of weapons and vehicle parts; at the end: the tier (read live 2026-11-28: "Medium
-- Sized Vehicle Fuel Cell", "Regis Drillshot FK7", "Scrap Sandbike Engine", "Healkit Mk2"). Never trimmed to nothing.
M.FRONT = { { 'medium', 'sized' }, { 'small' }, { 'medium' }, { 'large' },
    { 'regis' }, { 'adept' }, { 'house' }, { 'artisan' }, { 'scrap' } }

function M.trimmed(list)
    local i, j = 1, #list
    if j > i and list[j]:match('^mk%d+$') then j = j - 1 end
    local again = true
    while again do
        again = false
        for _, f in ipairs(M.FRONT) do
            if j - i + 1 > #f then
                local all = true
                for k = 1, #f do if list[i + k - 1] ~= f[k] then all = false break end end
                if all then i, again = i + #f, true break end
            end
        end
    end
    return { table.unpack(list, i, j) }
end

-- ---- categories --------------------------------------------------------------------------------------------------
-- The categories: the ones the game shows (the user, 2026-11-28). The game defines them as ItemCategoryData assets, a
-- display name and a tag query each (/Game/Dune/GUI/Data/ItemCategories, read live 2026-11-28): the fabricator menus'
-- trees (the item tooltips': "Sidearms", "Light Armor") and the Exchange's ("Garments", "Vehicles"). Left out: the vague
-- or mixed ones (Utility, Misc, Generic, Unique, Essentials, Combat, Construction, Exploration, Water Discipline), body
-- parts (Head, Chest...), vehicle slots (Chassis, Engine...), the augment groups (Garment, Melee, Ranged) and weapon
-- models (Maula Pistol...: item names cover them). The user's changes: the aliases (Armor, Clothing...), "Radiation
-- Suits" for the garments the game calls Utility, Consumables without vehicle fuel, Weapons without ammunition,
-- schematics only under Schematics, and no "Spice" (the game's is spiced food and drink only).
-- Each: { name, aliases, parent, any = tags (the item has a tag inside one of them), none = tags (and inside none of
-- these) }. A child is more specific than its parent.
local H = 'Items.Holsters.'
local RW = H .. 'RangedWeapons.'
local VB, VE = H .. 'Deployables.VehicleBase.', H .. 'Deployables.VehicleExtra.'
M.CATEGORIES = {
    { 'Garments', aliases = { 'Armor', 'Armour', 'Clothing', 'Clothes' }, any = { 'Items.Clothes' } },
    { 'Light Armor', parent = 'Garments', any = { 'Items.Clothes.ScoutArmor' } },
    { 'Heavy Armor', parent = 'Garments', any = { 'Items.Clothes.HeavyArmor' } },
    { 'Stillsuits', parent = 'Garments', any = { 'Items.Clothes.Stillsuit' } },
    { 'Radiation Suits', parent = 'Garments', any = { 'Items.Clothes.Utility' } },
    { 'Social', parent = 'Garments', any = { 'Items.Clothes.Social' } },
    { 'Weapons', any = { H .. 'MeleeWeapons', H .. 'RangedWeapons' } },
    { 'Melee Weapons', parent = 'Weapons', any = { H .. 'MeleeWeapons' } },
    { 'Short Blades', parent = 'Melee Weapons', any = { H .. 'MeleeWeapons.Knife' } },
    { 'Long Blades', parent = 'Melee Weapons', any = { H .. 'MeleeWeapons.Sword' } },
    { 'Ranged Weapons', parent = 'Weapons', any = { H .. 'RangedWeapons' } },
    { 'Sidearms', parent = 'Ranged Weapons', any = { RW .. 'Heavy.Pistol', RW .. 'Light.Pistol', RW .. 'Light.SMG' } },
    { 'Rifles', parent = 'Ranged Weapons', any = { RW .. 'Light.Rifle.BattleRifle', RW .. 'Light.Rifle.SpitDart' } },
    { 'Scatterguns', parent = 'Ranged Weapons', any = { RW .. 'Light.Shotgun', RW .. 'Heavy.Shotgun' } },
    { 'Heavy Weapons', parent = 'Ranged Weapons', any = { RW .. 'Heavy.Flamethrower', RW .. 'Heavy.Lasgun',
        RW .. 'Heavy.LMG', RW .. 'Heavy.RocketLauncher', RW .. 'Heavy.Fireballer' } },
    { 'Ammunition', aliases = { 'Ammo' }, any = { 'Items.Ammo' } },
    { 'Vehicles', aliases = { 'Vehicle Parts' }, any = { H .. 'Deployables.VehicleBase', H .. 'Deployables.VehicleExtra' } },
    { 'One Man Groundcar', parent = 'Vehicles', any = { VB .. 'Sandbike', VE .. 'Sandbike', VB .. 'Treadwheel',
        VE .. 'Treadwheel' } },
    { 'Four Man Groundcar', parent = 'Vehicles', any = { VB .. 'BuggyChoam', VB .. 'BuggySmugglers', VE .. 'BuggyChoam',
        VE .. 'BuggySmugglers' } },
    { 'Light Ornithopter', aliases = { 'Scout Ornithopter' }, parent = 'Vehicles', any = { VB .. 'LightOrniAtreides',
        VB .. 'LightOrniCHOAM', VB .. 'LightOrniSmugglers', VE .. 'LightOrniAtreides', VE .. 'LightOrniCHOAM',
        VE .. 'LightOrniSmugglers' } },
    { 'Medium Ornithopter', aliases = { 'Assault Ornithopter' }, parent = 'Vehicles', any = { VB .. 'MediumOrniCHOAM',
        VE .. 'MediumOrniCHOAM' } },
    { 'Carry-all', aliases = { 'Carrier Ornithopter' }, parent = 'Vehicles', any = { VB .. 'TransportOrniCHOAM',
        VE .. 'TransportOrniCHOAM' } },
    { 'Sandcrawler', parent = 'Vehicles', any = { VB .. 'SandcrawlerCHOAM', VE .. 'SandcrawlerChoam' } },
    { 'Building Tools', any = { H .. 'BuildingTools' } },
    { 'Cartography Tools', any = { H .. 'CartographyTools', 'Items.Maps' } },
    { 'Gathering Tools', any = { H .. 'GatheringTools' } },
    { 'Cutteray', parent = 'Gathering Tools', any = { H .. 'GatheringTools.Cutteray' } },
    { 'Static Compactor', parent = 'Gathering Tools', any = { H .. 'GatheringTools.Compactor' } },
    { 'Hydration Tools', any = { H .. 'HydrationTools' } },
    { 'Water Tool', parent = 'Hydration Tools', any = { H .. 'HydrationTools.Water' } },
    { 'Blood Tool', parent = 'Hydration Tools', any = { H .. 'HydrationTools.Blood' } },
    { 'Utility Tools', any = { H .. 'UtilityTools', 'Items.Ammo.Repair' } },
    { 'Power Pack', parent = 'Utility Tools', any = { H .. 'UtilityTools.Power' } },
    { 'Suspensor Belt', parent = 'Utility Tools', any = { H .. 'UtilityTools.Suspensor' } },
    { 'Shield', parent = 'Utility Tools', any = { H .. 'UtilityTools.Shield' } },
    { 'Deployables', any = { H .. 'Deployables' }, none = { H .. 'Deployables.VehicleBase', H .. 'Deployables.VehicleExtra' } },
    { 'Consumables', any = { 'Items.Consumables' }, none = { 'Items.Consumables.BuildableSets',
        'Items.Consumables.Customizations' } },
    { 'Healkit', parent = 'Consumables', any = { 'Items.Consumables.Health' } },
    { 'Raw Resources', any = { 'Items.RawResources' } },
    { 'Refined Resources', any = { 'Items.RefinedResources' } },
    { 'Components', any = { 'Items.CraftedResources' } },
    { 'Fuel', any = { 'Items.RawResources.Fuel', 'Items.RawResources.SolidFuel', 'Items.RefinedResources.Fuel' } },
    { 'Augmentations', aliases = { 'Augments' }, any = { 'Items.Augment' } },
    { 'Schematics', any = { 'Items.Schematics' }, schematics = true }, -- also what the game describes as a schematic
}

local CATEGORY = {}     -- by name
local BY_NAME = {}      -- a category's name or alias, as text -> the category
local BY_PART = {}      -- a run of words in a name or alias, as text -> { categories }
local CATEGORY_LONGEST = 1
for _, c in ipairs(M.CATEGORIES) do c.name = c[1]; CATEGORY[c.name] = c end
for _, c in ipairs(M.CATEGORIES) do
    local depth, p = 1, c.parent
    while p do depth, p = depth + 1, CATEGORY[p].parent end
    c.depth = depth
    for _, n in ipairs({ c.name, table.unpack(c.aliases or {}) }) do
        local w = words(n)
        BY_NAME[key(w)] = c
        CATEGORY_LONGEST = math.max(CATEGORY_LONGEST, #w)
        for i = 1, #w do
            for j = i, #w do
                local list = BY_PART[key(w, i, j)] or {}
                BY_PART[key(w, i, j)] = list
                local seen = false
                for _, x in ipairs(list) do seen = seen or x == c end
                if not seen then list[#list + 1] = c end
            end
        end
    end
end

-- Is tag inside (or equal to) tag q?
local function under(tag, q) return tag == q or tag:sub(1, #q + 1) == q .. '.' end
local function depthOf(tag) return select(2, tag:gsub('%.', '')) + 1 end

local function isSchematic(info, set)
    if set and set[info.name] then return true end
    for _, t in ipairs(info.tags or {}) do if under(t, 'Items.Schematics') then return true end end
    return false
end

-- How specifically category c takes an item with these tags: the depth of the category's tag it is in ("Light
-- Armor"'s Items.Clothes.ScoutArmor, 3, beats "Garments"' Items.Clothes, 2), or nil if it doesn't take it.
local function categoryDepth(c, tags, schematic)
    if c.schematics and schematic then return 2 end
    for _, q in ipairs(c.none or {}) do
        for _, t in ipairs(tags) do if under(t, q) then return nil end end
    end
    local best = nil
    for _, q in ipairs(c.any) do
        for _, t in ipairs(tags) do
            if under(t, q) and (not best or depthOf(q) > best) then best = depthOf(q) end
        end
    end
    return best
end

-- Does the category (by name) take the item ({ name, tags })? schematicNames: as names.schematic.
function M.inCategory(name, info, schematicNames)
    local c = CATEGORY[name]
    return c ~= nil and categoryDepth(c, info.tags or {}, isSchematic(info, schematicNames)) ~= nil
end

-- ---- what the item names tell --------------------------------------------------------------------------------------
-- From a list of names: { full = { [text] = true } (the names of real items, not schematics), trim = (the same,
-- trimmed), runs = (every run of up to MAX_RUN words in any name, schematics too), longest }. The game's list is read
-- once (game.lua), so what it tells is worked out once too.
local MAX_RUN = 8

-- A name no player can hold: a placeholder row of the item tables (read live 2026-12-13: 782 of 4741 rows, none of them
-- carrying an item category tag). An underscore anywhere ("XX_Cut", "NA_WEAPON_..._NAME", "Literjon_03"), a first character
-- of < or [ ("<MISSING STRING TABLE ENTRY>", "[DEPRECATED] ..."), a start of XX or NOTUSED, or "Test" as the first word.
function M.isJunkName(name)
    return name:find('_', 1, true) ~= nil or name:find('^[<%[]') ~= nil or name:find('^XX') ~= nil
        or name:find('^NOTUSED') ~= nil or name:find('^Test%f[%A]') ~= nil
end

-- Quest items carry this tag (240 of the 241 rows with it have no item category tag; the 241st is a ceremonial sword).
M.QUEST_TAG = 'Items.Contract'

local function learn(K, name, schematic)
    local w = words(name)
    if #w == 0 then return end
    if not schematic then
        K.full[key(w)] = true
        K.trim[key(M.trimmed(w))] = true
    end
    for i = 1, #w do
        for j = i, math.min(#w, i + MAX_RUN - 1) do K.runs[key(w, i, j)] = true end
    end
    K.longest = math.max(K.longest, math.min(#w, MAX_RUN))
end

local learned = setmetatable({}, { __mode = 'k' })
local function knowledge(names)
    local K = learned[names]
    if not K then
        K = { full = {}, trim = {}, runs = {}, longest = 1 }
        local schematic, quest = names.schematic or {}, names.quest or {}
        for _, n in ipairs(names) do
            if not (M.isJunkName(n) or quest[n]) then learn(K, n, schematic[n]) end
        end
        learned[names] = K
    end
    return K
end

local NO_NAMES = {}
-- What one plan works out, and remembers: what the names tell (the game's and the catalog's), the items' words, the
-- storage names' keywords, and how each storage name takes each item. catalog and names as for M.plan.
function M.context(catalog, names)
    names = names or NO_NAMES
    local ctx = { K = knowledge(names), own = { full = {}, trim = {}, runs = {}, longest = 1 },
        schematic = names.schematic or {}, facts = {}, keywords = {}, matches = {}, accepted = {} }
    for _, info in pairs(catalog or {}) do
        local isQuest = false
        for _, t in ipairs(info.tags or {}) do isQuest = isQuest or under(t, M.QUEST_TAG) end
        if not (isQuest or M.isJunkName(info.name)) then learn(ctx.own, info.name, isSchematic(info, ctx.schematic)) end
    end
    ctx.longest = math.max(ctx.K.longest, ctx.own.longest, CATEGORY_LONGEST)
    return ctx
end
local function known(ctx, field, text) return ctx.K[field][text] or ctx.own[field][text] or false end

local function facts(ctx, info)
    local f = ctx.facts[info]
    if not f then
        local w = words(info.name)
        f = { words = w, full = key(w), trim = key(M.trimmed(w)), tags = info.tags or {},
            schematic = isSchematic(info, ctx.schematic) }
        ctx.facts[info] = f
    end
    return f
end

-- ---- a storage's name ----------------------------------------------------------------------------------------------
-- A storage name's keywords: { { words, key, item (a real item's name, whole or trimmed), category (the category it
-- names), part (neither: part of names), parts (the categories whose names it is part of), takes (it takes something in
-- the game) } }, with .takes for the whole name (false: the player's own name).
function M.keywords(name, ctx)
    local hit = ctx.keywords[name]
    if hit then return hit end
    local out = { takes = false }
    local w = words(name)
    local i = 1
    while i <= #w do
        local took = 1
        for n = math.min(#w - i + 1, ctx.longest), 2, -1 do
            local k = key(w, i, i + n - 1)
            if BY_NAME[k] or BY_PART[k] or known(ctx, 'runs', k) then took = n break end
        end
        local list = { table.unpack(w, i, i + took - 1) }
        local k = key(list)
        local kw = { words = list, key = k, category = BY_NAME[k] }
        kw.item = known(ctx, 'full', k) or known(ctx, 'trim', k)
        if not (kw.item or kw.category) then kw.part, kw.parts = true, BY_PART[k] end
        kw.takes = kw.item or kw.category ~= nil or kw.parts ~= nil or known(ctx, 'runs', k)
        out.takes = out.takes or kw.takes
        out[#out + 1] = kw
        i = i + took
    end
    ctx.keywords[name] = out
    return out
end

-- Is the storage name the player's own (it takes nothing in the game)? Such a storage is never filled nor emptied.
function M.isLabel(name, ctx) return #words(name) > 0 and not M.keywords(name, ctx).takes end

-- ---- ranking -----------------------------------------------------------------------------------------------------
-- A storage name's facts, worked out once per name: a plan asks of every storage for every stack, and splitting a name into words
-- is a pattern match (2026-12-14: 19% of a round's time in a base of 86 storages).
local nameFacts, nameFactsCount = {}, 0
local function factsOfName(name)
    local f = nameFacts[name]
    if not f then
        local w = words(name)
        f = { dump = w[1] == 'dump' and #w == 1, named = #w > 0 }
        if nameFactsCount >= 4096 then nameFacts, nameFactsCount = {}, 0 end -- (a few dozen names in a base: this never happens)
        nameFacts[name], nameFactsCount = f, nameFactsCount + 1
    end
    return f
end
local function isDump(storage) return factsOfName(storage.name).dump end
M.isDump = isDump

local function receives(storage) return storage.kind == 'storage' and not isDump(storage) end

local function better(a, b) -- rank a strictly better than rank b?
    for i = 1, #a do
        if a[i] ~= b[i] then return a[i] > b[i] end
    end
    return false
end
M.better = better

-- How the storage name takes the item: { level, a, b, c } (6: named after it with its tier, 5: named after it, 4: part
-- of its name, 3: its category, 2: part of its category's name; a..c break ties), or nil. Remembered for the plan.
local function match(ctx, name, info)
    local byName = ctx.matches[name]
    if not byName then byName = {}; ctx.matches[name] = byName end
    local m = byName[info]
    if m ~= nil then return m or nil end
    local f, list, best = facts(ctx, info), M.keywords(name, ctx), nil
    local function offer(c) if not best or better(c, best) then best = c end end
    for _, kw in ipairs(list) do
        if kw.item and not f.schematic then
            if f.full == kw.key then offer({ 6, 0, 0, 0 }) elseif f.trim == kw.key then offer({ 5, 0, 0, 0 }) end
        end
        if kw.category then
            local d = categoryDepth(kw.category, f.tags, f.schematic)
            if d then offer({ 3, d, kw.category.depth, 0 }) end
        end
        if kw.part then
            local at = find(f.words, kw.words)
            if at then offer({ 4, #kw.words, -at, #list == 1 and 1 or 0 }) end
            for _, c in ipairs(kw.parts or {}) do
                local d = categoryDepth(c, f.tags, f.schematic)
                if d then offer({ 2, d, c.depth, 0 }) end
            end
        end
    end
    byName[info] = best or false
    return best
end

-- Can a specialized storage contain the item? rule: { label, items = { [template] = true }, tags = { tag, ... }, invert },
-- the game's own (DT_ItemTableContainerItems, read by game.lua; the test is UGameItemUtils', read in the executable
-- 2026-12-07): the item's template is listed, or it has a tag inside a listed one (the game looks at its tags and their
-- parents); `invert` turns that round (none of the six does). By tags and template only: not the description, which the
-- category "Schematics" also goes by, so a schematic without the schematic tag is not the Schematic Archive's.
function M.accepts(rule, template, info)
    local hit = template ~= nil and rule.items[template] == true
    if not hit then
        for _, q in ipairs(rule.tags) do
            for _, t in ipairs(info.tags or {}) do hit = hit or under(t, q) end
        end
    end
    return hit ~= (rule.invert == true)
end

-- How a storage ranks for an item (bigger is better): { level, a, b, c, held } (levels as for match; 7: a specialized
-- storage that can contain it; 1: it holds the item and its name doesn't take it; 0: none of these). What a specialized
-- storage holds is taken as what it can contain (the game let it in), so a rule read wrongly can't empty one. ctx: from
-- M.context; template (optional): the item's, as the rule lists templates.
-- M.accepts, remembered for the plan (ctx.accepted[rule][template], with the info it was worked out for): a rule's answer for an item
-- never changes, and it is asked for every stack against every specialized storage.
local function accepted(ctx, rule, template, info)
    local byRule = ctx.accepted and template ~= nil and (ctx.accepted[rule] or {})
    if not byRule then return M.accepts(rule, template, info) end
    ctx.accepted[rule] = byRule
    local hit = byRule[template]
    if hit and hit.info == info then return hit.answer end
    local answer = M.accepts(rule, template, info)
    byRule[template] = { info = info, answer = answer }
    return answer
end

-- The five numbers of a rank, as values: the planner asks it of every storage for every stack, and builds the table only for the
-- storages that can take the stack (rank is M.rank's table).
local function rankValues(storage, info, held, ctx, template)
    held = held or 0
    if storage.specialized and (held > 0 or accepted(ctx, storage.specialized, template, info)) then return 7, 0, 0, 0, held end
    local m = match(ctx, storage.name, info)
    if m then return m[1], m[2], m[3], m[4], held end
    if held > 0 then return 1, held, 0, 0, 0 end
    return 0, 0, 0, 0, 0
end

function M.rank(storage, info, held, ctx, template)
    return { rankValues(storage, info, held, ctx, template) }
end

-- ---- room --------------------------------------------------------------------------------------------------------
-- How many of the item (template) the storage can take: room left in its own stacks of it, plus free slots, both
-- bounded by its free volume.
local NOBODY = {} -- (nothing refused: a table to look in, never written to)
local function room(storage, template, info)
    local usedSlots, usedVolume, stackRoom = 0, 0, 0
    for _, it in ipairs(storage.items) do
        usedSlots = usedSlots + 1
        local other = storage.catalogOf and storage.catalogOf(it.template)
        usedVolume = usedVolume + it.count * (other and other.size or 0)
        if it.template == template then stackRoom = stackRoom + math.max(0, info.stack - it.count) end
    end
    local bySlots = stackRoom + math.max(0, storage.slots - usedSlots) * info.stack
    if info.size and info.size > 0 then
        -- The game checks volume in double precision on the float sizes: it refused 3042 Fuel Cells (3042 x
        -- 0.2000000030 = 608.4000091) into a storage with 608.4 free (found live 2026-11-29, after 0.3.0 had allowed
        -- such fits). A quotient a hair under a whole number still counts when that many fit.
        local free = storage.volume - usedVolume
        local n = math.floor(free / info.size)
        if (n + 1) * info.size <= free then n = n + 1 end
        while n > 0 and n * info.size > free do n = n - 1 end
        return math.max(0, math.min(bySlots, n))
    end
    return math.max(0, bySlots)
end
M.room = room

-- ---- the storage report ------------------------------------------------------------------------------------------
-- One line per storage name, with the volume used and held by all the storages of that name: "Iron: 1688/4000 (42%)"
-- (the user, 2026-11-29). Items' names first, then parts of item names, categories, parts of category names, the
-- player's own names, the specialized storages never renamed (a line per kind: "Mineral Vault"), and the default
-- storages last, as "Uncategorized"; alphabetical within each. A name counts where
-- its strongest keyword does (a category's name with the categories, even when an item trims to it: "Fuel Mk2",
-- "Regis Component"), and storages count only under their own name ("Iron Ore" isn't added to "Raw Resources").
-- Outputs and Dump are left out. catalog and names as for M.plan.
function M.report(storages, catalog, names)
    local ctx = M.context(catalog, names)
    local groups, list = {}, {}
    for _, s in ipairs(storages) do
        if receives(s) and (s.volume or 0) > 0 then
            local w = words(s.name)
            local key, label, order = '', 'Uncategorized', 7
            if #w > 0 then
                key, label, order = table.concat(w, ' '), s.name:match('^%s*(.-)%s*$'), 5
                for _, kw in ipairs(M.keywords(s.name, ctx)) do
                    local o = 5
                    if kw.category then o = 3 elseif kw.item then o = 1 elseif kw.parts then o = 4 elseif kw.takes then o = 2 end
                    order = math.min(order, o)
                end
            elseif s.specialized then
                key, label, order = '#' .. s.specialized.label, s.specialized.label, 6 -- no word makes a key starting with #
            end
            local g = groups[key]
            if not g then
                g = { label = label, order = order, used = 0, volume = 0 }
                groups[key], list[#list + 1] = g, g
            end
            g.volume = g.volume + s.volume
            for _, it in ipairs(s.items) do
                local info = catalog[it.template]
                g.used = g.used + it.count * (info and info.size or 0)
            end
        end
    end
    table.sort(list, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        return a.label:lower() < b.label:lower()
    end)
    local lines = {}
    for _, g in ipairs(list) do
        lines[#lines + 1] = string.format('%s: %d/%d (%d%%)', g.label, math.floor(g.used + 0.5), math.floor(g.volume + 0.5),
            math.floor(100 * g.used / g.volume + 0.5))
    end
    return lines
end

-- One page of the report: the title ("Storage report", with "2/3" when there is more than one page) and up to perPage
-- lines (the user, 2026-11-29: pages, so the message never grows with the base). page wraps round: after the last
-- page, the first. Returns the text and the page shown.
function M.reportPage(lines, page, perPage)
    local pages = math.max(1, math.ceil(#lines / perPage))
    page = (page - 1) % pages + 1
    local out = { pages > 1 and string.format('Storage report %d/%d', page, pages) or 'Storage report' }
    for i = (page - 1) * perPage + 1, math.min(#lines, page * perPage) do out[#out + 1] = lines[i] end
    if #lines == 0 then out[#out + 1] = 'No storages in this base' end
    return table.concat(out, '\n'), page
end


-- ---- the plan ----------------------------------------------------------------------------------------------------
-- The moves to make now, best first, at most `limit`: { from, slot, to, count, template, id, partial (only part of
-- the stack: the game splits it) }; a merge of two stacks in one storage has from == to. The storages' item lists are
-- updated as if each move had been made, so later moves in the same plan see the room they leave.
-- avoid (optional): { [template] = { [storage id] = true } }: storages the game refused the item into (main.lua).
-- only (optional): the id of the one source to sweep; nothing else is moved (M.deposit).
-- A stack marked `list` (Scripts/lists.lua: an item of the Blacklist or Trash chests, in a chest or Dump) is never moved or
-- merged here, but it still takes its room: the blacklist keeps it where it is, the trash list sends it to a bin (feed.lua).
-- opts (optional, M.deposit's): black = { [template] = true } the blacklisted items: a stack of one in the swept source goes
-- to a storage that already holds the item (a Dump counts), most held first, never to another (it stays when they are
-- full); where none holds it, into the storage with id opts.dump if given, else by the usual rules.
function M.plan(storages, catalog, limit, names, avoid, only, opts)
    limit = limit or 20
    opts = opts or {}
    local ctx = M.context(catalog, names)
    local moves = {}
    for _, s in ipairs(storages) do s.catalogOf = function(template) return catalog[template] end end
    local function named(s) return factsOfName(s.name).named end
    -- How many of an item a storage holds, asked for every stack against every storage: counted once per storage (by template) and
    -- kept in step by `move`, the one place where a plan changes what a storage holds (a merge moves a count within a storage).
    local heldMap = {}
    -- M.room, asked for every stack against every storage that could take it: worked out once for a storage and an item, and forgotten
    -- for a storage when the plan changes what it holds (a move, a stack taken out: the only two places).
    local roomMemo = {}
    local function roomIn(storage, template, info)
        local byTemplate = roomMemo[storage]
        if not byTemplate then
            byTemplate = {}
            roomMemo[storage] = byTemplate
        end
        local n = byTemplate[template]
        if n == nil then
            n = room(storage, template, info)
            byTemplate[template] = n
        end
        return n
    end
    local function heldIn(storage, template)
        local byTemplate = heldMap[storage]
        if not byTemplate then
            byTemplate = {}
            for _, it in ipairs(storage.items) do
                if it.template ~= nil then byTemplate[it.template] = (byTemplate[it.template] or 0) + it.count end
            end
            heldMap[storage] = byTemplate
        end
        return byTemplate[template] or 0
    end
    local targets = {} -- the storages that receive: not outputs or Dump, not the player's own, not without any room
    for _, s in ipairs(storages) do
        if receives(s) and s.slots > 0 and s.volume > 0 and not M.isLabel(s.name, ctx) then targets[#targets + 1] = s end
    end
    table.sort(targets, function(a, b) return tostring(a.id) < tostring(b.id) end)

    -- The best storage with room for some of the `count` of the item, ranked better than floor (nil: any rank), and
    -- how many it takes. A specialized storage takes what it can contain, never overflow; a named storage takes what its
    -- name takes; a default one what it holds already, and anything when overflowOk. Between equals, the one taking
    -- more of them, then the one with more room, so a stack isn't spread over small chests while an empty container
    -- could take it whole.
    -- The targets an item can ever go to, in the order of `targets` (found once for each item): a named storage that is not specialized takes
    -- only what its name takes, a rank of level 2 or more, whatever it holds, so the others (most of a base's) are never looked at again.
    local candidatesOf = {}
    local function candidates(template, info)
        local list = candidatesOf[template]
        if not list then
            list = {}
            for _, t in ipairs(targets) do
                if t.specialized or not named(t) or (rankValues(t, info, 0, ctx, template)) >= 2 then list[#list + 1] = t end
            end
            candidatesOf[template] = list
        end
        return list
    end

    local function destination(template, count, info, from, floor, overflowOk)
        local best, bestRank, bestTakes, bestRoom = nil, nil, 0, 0
        local refused = avoid and avoid[template] or NOBODY
        for _, t in ipairs(candidates(template, info)) do
            if t ~= from and not refused[t.id] then
                local level, a, b, c, held = rankValues(t, info, heldIn(t, template), ctx, template)
                local ok
                if t.specialized then ok = level == 7
                elseif named(t) then ok = level >= 2 else ok = level >= 1 or overflowOk end
                local r = ok and { level, a, b, c, held }
                if ok and (not floor or better(r, floor))
                    and (not bestRank or better(r, bestRank) or not better(bestRank, r)) then
                    local n = roomIn(t, template, info)
                    local takes = math.min(n, count)
                    if takes > 0 and (not bestRank or better(r, bestRank) or takes > bestTakes
                        or (takes == bestTakes and n > bestRoom)) then
                        best, bestRank, bestTakes, bestRoom = t, r, takes, n
                    end
                end
            end
        end
        return best, bestTakes
    end

    local function move(from, it, to, info, n)
        moves[#moves + 1] = { from = from.id, slot = it.slot, to = to.id, count = n, template = it.template, id = it.id,
            partial = n < it.count or nil }
        it.count = it.count - n
        roomMemo[from], roomMemo[to] = nil, nil
        local heldFrom, heldTo = heldMap[from], heldMap[to]
        if heldFrom then heldFrom[it.template] = heldFrom[it.template] - n end
        if heldTo then heldTo[it.template] = (heldTo[it.template] or 0) + n end
        local placed = n
        for _, own in ipairs(to.items) do -- into its own stacks of the item first
            if placed <= 0 then break end
            if own.template == it.template and own.count < info.stack then
                local add = math.min(placed, info.stack - own.count)
                own.count, placed = own.count + add, placed - add
            end
        end
        while placed > 0 do
            local add = math.min(placed, info.stack)
            to.items[#to.items + 1] = { slot = -1, template = it.template, count = add }
            placed = placed - add
        end
    end

    -- A blacklisted stack (opts.black) to where the item already is: the storages (Dump too) holding it, the one holding most
    -- first. Where none holds it, into the storage opts.dump. False when neither: the usual rules apply. True otherwise,
    -- whatever was moved: what does not fit stays (a blacklisted item goes nowhere else).
    local function toHolders(source, it, info)
        local refused = avoid and avoid[it.template] or {}
        local holders = {}
        for _, t in ipairs(storages) do
            if t ~= source and (isDump(t) or (receives(t) and not M.isLabel(t.name, ctx))) and t.slots > 0 and t.volume > 0
                and heldIn(t, it.template) > 0 then
                holders[#holders + 1] = t
            end
        end
        if #holders == 0 and opts.dump then
            for _, t in ipairs(storages) do
                if t ~= source and t.id == opts.dump then holders[1] = t end
            end
        end
        if #holders == 0 then return false end
        while it.count > 0 and #moves < limit do
            local best, bestHeld, bestTakes, bestRoom
            for _, t in ipairs(holders) do
                if not refused[t.id] then
                    local held, n = heldIn(t, it.template), roomIn(t, it.template, info)
                    if n > 0 and (not best or held > bestHeld or (held == bestHeld and n > bestRoom)) then
                        best, bestHeld, bestTakes, bestRoom = t, held, math.min(n, it.count), n
                    end
                end
            end
            if not best then break end
            move(source, it, best, info, bestTakes)
        end
        return true
    end

    -- Each item of the source to the best storage with room, the rest to the next, and so on. An output's (and Dump's)
    -- items go anywhere; a storage's only to a better storage, unless its name doesn't take them (misplaced).
    local function sweep(source, isOutput)
        local i = 1
        while i <= #source.items and #moves < limit do
            local it = source.items[i]
            local info = catalog[it.template]
            if info and it.count > 0 and it.slot >= 0 and not it.list then -- slot -1: placed by this plan, not in the game yet
                if not (opts.black and opts.black[it.template] and toHolders(source, it, info)) then
                    local floor, overflowOk = nil, isOutput
                    if not isOutput then
                        floor = M.rank(source, info, heldIn(source, it.template), ctx, it.template)
                        if named(source) and floor[1] < 2 then floor, overflowOk = nil, true end
                    end
                    while it.count > 0 and #moves < limit do
                        local to, n = destination(it.template, it.count, info, source, floor, overflowOk)
                        if not to then break end
                        move(source, it, to, info, n)
                    end
                end
            end
            if it.count == 0 then
                table.remove(source.items, i)
                roomMemo[source] = nil
            else
                i = i + 1
            end
        end
    end

    -- outputs (machines, Dump) first, then storages that hold an item a better storage should have
    for _, s in ipairs(storages) do
        if #moves >= limit then break end
        if (s.kind == 'output' or isDump(s)) and (not only or s.id == only) then sweep(s, true) end
    end
    for _, s in ipairs(only and {} or targets) do
        if #moves >= limit then break end
        sweep(s, false)
    end
    -- then stacks of one item in one storage, merged: the smallest onto the biggest, when they fit one stack
    for _, s in ipairs(only and {} or targets) do
        local byTemplate = {}
        for _, it in ipairs(s.items) do
            if it.slot >= 0 and it.count > 0 and catalog[it.template] and not it.list then
                local list = byTemplate[it.template] or {}
                byTemplate[it.template] = list
                list[#list + 1] = it
            end
        end
        for template, list in pairs(byTemplate) do
            if #moves >= limit then break end
            if #list >= 2 and not (avoid and avoid[template] and avoid[template][s.id]) then
                table.sort(list, function(a, b) return a.count < b.count end)
                local small, big = list[1], list[#list]
                if small.count + big.count <= catalog[template].stack then
                    moves[#moves + 1] = { from = s.id, slot = small.slot, to = s.id, count = small.count,
                        template = template, id = small.id }
                    big.count, small.count = big.count + small.count, 0
                end
            end
        end
    end
    for _, s in ipairs(storages) do s.catalogOf = nil end
    return moves
end

-- ---- a round that would find nothing again ---------------------------------------------------------------------------
-- M.plan answers from its arguments alone, so a round whose arguments are the last round's (of the same base), when that one found
-- nothing to move, finds nothing again: main.lua then skips the planner, which took 60 of the 105 ms of every steady round with a big
-- base (2026-12-14, a hitch every 10 s). This is the text to compare: everything M.plan reads, with the items of a storage given by
-- its inventory's checksum (sums[storage id]), which changes with every change of what it holds (game.items caches by it, so the
-- planner already sees nothing the checksum does not tell) and by how many stacks the record has. extra: text of whatever else
-- decides what the records hold (the stacks set aside while a refuel is on, the Blacklist and Trash lists that mark stacks).
-- A storage with no sum gives a text that is never the same twice: never skipped.
local signatureSerial = 0
function M.signature(storages, sums, catalog, limit, names, avoid, extra)
    local parts = { tostring(limit), tostring(names), tostring(extra) }
    for _, s in ipairs(storages) do
        local sum = sums[s.id]
        if sum == nil then
            signatureSerial = signatureSerial + 1
            sum = 'unread ' .. signatureSerial
        end
        parts[#parts + 1] = string.format('%s|%s|%s|%s|%s|%s|%s|%d', s.id, s.kind, s.name, s.slots, s.volume, tostring(s.specialized),
            sum, #s.items)
    end
    local templates = {}
    for template in pairs(catalog) do templates[#templates + 1] = template end
    table.sort(templates)
    for _, template in ipairs(templates) do
        local c = catalog[template]
        parts[#parts + 1] = string.format('%s|%s|%s|%s', template, c.name, c.stack, c.size)
    end
    local refusals = {}
    for template, ids in pairs(avoid or {}) do
        for id in pairs(ids) do refusals[#refusals + 1] = template .. '\n' .. tostring(id) end
    end
    table.sort(refusals)
    parts[#parts + 1] = table.concat(refusals, ';')
    return table.concat(parts, '\n')
end

-- ---- Quick Deposit on a Storage Terminal or a Dump ----------------------------------------------------------------
-- The game's Quick Deposit puts the stacks of the player's backpack that match what the storage they look at holds into
-- it. On a Terminal or a Dump (the user, 2026-12-09) it takes everything the whole network holds: every stack of the
-- backpack whose item some storage of the network holds goes where the sorter would put it.

-- The templates the network holds: every item in a storage that receives (not an output, not a Dump). storages may
-- be those of several bases.
function M.heldTemplates(storages)
    local held = {}
    for _, s in ipairs(storages) do
        if receives(s) then
            for _, it in ipairs(s.items) do held[it.template] = true end
        end
    end
    return held
end

-- The backpack's stacks that the network holds the item of (the backpack's record is `source`, an output; `held` from
-- M.heldTemplates): the moves that put them where the sorter would, at most `limit`. Only the source is swept: the
-- storages themselves are left as they are. storages: the storages of the one base the stacks go into. catalog, names
-- and avoid as for M.plan; opts as M.plan's (the blacklisted items, and the Dump tapped). Stacks nothing can take (no room,
-- or no storage for them) are not moved.
function M.deposit(storages, source, held, catalog, limit, names, avoid, opts)
    local kept = {}
    for _, it in ipairs(source.items) do
        if held[it.template] then kept[#kept + 1] = it end
    end
    source.items = kept
    local list = {}
    for i, s in ipairs(storages) do list[i] = s end
    list[#list + 1] = source
    return M.plan(list, catalog, limit, names, avoid, source.id, opts)
end

return M
