-- Landsraad Hotline: whom it calls, the 25 house representatives and the six Landsraad vendors (read from the game's files, 2026-12-24).
-- `title` is what the prompt shows. For each house: the name the game shows,
-- the representative's name, the conversation (DA_Dialogue_<talk>) and the body, or for the two without a finished body in the files their
-- row in DT_NPCConfigs_Named, which the game's spawner puts together. `id` is the house as the files spell it (DA_House<id>).
local R = {}

local BODIES = '/Game/Dune/Characters/BakedCOIs/NamedNPCs/'
local function conversation(talk) return string.format('/Game/Dune/NPCs/Dialogue/Generated/DA_Dialogue_%s.DA_Dialogue_%s', talk, talk) end
local function finished(look, kind) -- a body in the files: the look's name and its type (1 or 2)
    local name = string.format('SK_Landsraad_%s_Landsraad_%s_BodyType_%d', look, look, kind)
    return BODIES .. name .. '.' .. name
end

local function rep(id, name, talk, body, house) -- body: the type of the finished one, or the row to spawn
    local whole = type(body) == 'number'
    return { id = id, house = house or id, name = name, title = string.format('House %s: %s', house or id, name), tree = conversation(talk),
        row = not whole and body or nil, body = whole and finished(id, body) or nil }
end

-- A vendor. Arrakeen and Harko Village have one of each kind, with the same six shops; these are Arrakeen's. The reply that opens the shop
-- does not say which: the game takes it from the character. `shop` is that shop (EVendorId).
local function vendor(kind, talk, look, body, shop)
    local name = 'Landsraad ' .. kind .. ' Vendor'
    return { id = 'Vendor' .. kind, name = name, title = name, tree = conversation(talk), body = finished(look, body), shop = shop }
end

R.LIST = { -- as the prompt steps through them: by house, then the vendors
    rep('Alexin', 'Graem Candis', 'x322q', 1),
    rep('Argosaz', 'Havadisa Argosaz', 'pmmb5', 'nv3pi'),
    rep('Dyvetz', 'Lady Thusnelda', 'cqymm', 2),
    rep('Ecaz', 'Dren Silar', 'ik7js', 1),
    rep('Hagal', 'Theo Skordi', 'y1abs', 1),
    rep('Hurata', 'Desmond Mercer', 'bxr3c', 1),
    rep('Imota', 'Captain Ishago Imota', 'd3qry', 1),
    rep('Kenola', 'Mara Bleak', 'ecun3', 2),
    rep('Lindaren', 'Juno Ezura', 'o7j50', 2),
    rep('Maros', 'Marwan Coel', 'cyu6u', 1),
    rep('Mikkarol', 'Dax Reyder', 'v1rgk', 1, 'Mikarrol'),
    rep('Moritani', 'Lupino Ord', 'xsfqc', 1),
    rep('Mutelli', 'Amarigo Mutelli', 'tngk6', 1),
    rep('Novebruns', 'Zephyrine Tuma', 'oq3od', 2),
    rep('Richese', 'Asher Vandor', 'h1gej', 1),
    rep('Sor', 'Zillah', 'r8q81', 2),
    rep('Spinette', 'Daryna Danylo', 'dk5z1', 2, 'Spinnette'),
    rep('Taligari', 'Barnabas Brightmorn', 'b5o2f', 1),
    rep('Thorvald', 'Theodoric Ein', 'fut57', 1),
    rep('Tseida', 'Amadi Ikeni', 'oqkig', 2),
    rep('Varota', 'Heldabor Deseo', 'cydeb', 2),
    rep('Vernius', 'Chayson Vernius', 'v2hht', 1),
    rep('Wallach', 'Vera Vogel', 'qdp23', 2),
    rep('Wayku', 'Luciana', 'uxdjx', 2),
    rep('Wydras', 'Pennethorne Larkspur', 'knl68', 'sj4h2'),
    vendor('Armor', 'e02vf', 'Armour_Vendor_Arrakeen', 2, 'LandsraadVendor_Armor'),
    vendor('Cosmetic', 'i415r', 'CosmVendor_Arrakeen', 2, 'Chapter3_SwatchesVendor'),
    vendor('Crafting', 'rqaj0', 'CraftVendor_Arrakeen', 1, 'Chapter3_HouseCreditsVendor'),
    vendor('Tools', 'algsw', 'Utilities_Vendor_Arrakeen', 2, 'LandsraadVendor_Utilities'),
    vendor('Vehicle', 'pf7qf', 'Vehicle_Vendor_Arrakeen', 2, 'LandsraadVendor'),
    vendor('Weapons', 'wb2vi', 'Weapon_Vendor_Arrakeen', 2, 'LandsraadVendor_Weapons'),
}

-- The place in the list of an id; 1 for one it does not know.
function R.index(id)
    for i, r in ipairs(R.LIST) do if r.id == id then return i end end
    return 1
end

-- The representative `step` places after (or before) index i, round the list.
function R.step(i, step) return (i - 1 + step) % #R.LIST + 1 end

-- Gives a vendor's copy its shop (live, 2026-12-24: the shops open and sell). True when the character has it.
function R.giveShop(npc, r)
    return pcall(function() npc.m_VendorIdOverride.Name = FName(r.shop) end)
        and select(2, pcall(function() return npc.m_VendorIdOverride.Name:ToString() end)) == r.shop
end

-- The events of a conversation that need the house's name. The game leaves it empty in all 25 (with the real representative it takes the
-- house from elsewhere, not found): with it empty the reply "I'm here for my reward" does nothing, with it written in the window opens
-- (live, 2026-12-24, Graem Candis and Lupino Ord).
local EVENTS = { OpenLandsraadRewardClaimGuiEvent = true, LandsraadRevealTaskEvent = true, GiveLandsraadRewardToPlayerEvent = true }

-- Writes the house's name into those events of a loaded conversation: how many it wrote or found written.
function R.fillHouse(tree, r)
    local function call(f) local ok, v = pcall(f) if ok then return v end end
    local function valid(o) return o ~= nil and call(function() return o:IsValid() end) == true end
    local function element(list, i) -- within the array: reading past its end would grow it
        local e = call(function() return list[i] end)
        return e ~= nil and (call(function() return e:get() end) or e) or nil
    end
    local function size(list) return list and call(function() return list:GetArrayNum() end) or 0 end
    local house, n = 'DA_House' .. r.id, 0
    local nodes = call(function() return tree.Data end)
    for i = 1, size(nodes) do
        local node = element(nodes, i)
        local events = node and call(function() return node.Events end)
        for j = 1, size(events) do
            local e = element(events, j)
            local class = valid(e) and call(function() return e:GetClass() end)
            local name = valid(class) and call(function() return class:GetFName():ToString() end)
            if name and EVENTS[name] then
                if call(function() return e.HouseName:ToString() end) == 'None' then call(function() e.HouseName = FName(house) end) end
                if call(function() return e.HouseName:ToString() end) == house then n = n + 1 end
            end
        end
    end
    return n
end

return R
