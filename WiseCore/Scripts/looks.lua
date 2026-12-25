-- WiseCore: the looks of our pieces. They share their base's game class (a WC_ATM is a BP_SpiceSiloContainer_C
-- whose m_BuildingType is WC_ATM), so a model can't be changed on the class: it is changed on every piece instead.
-- A pass every LOOK_MS lists each base class (FindAllOf: no lookups that can miss):
--   * placed pieces (and the game's hidden copies) are dressed ONCE, when they first appear: the model on its part,
--     the hidden parts hidden. After that the piece's own mod may change its parts (the ATM turns SM_Base into an
--     invisible box and draws its terminal elsewhere), and WiseCore never fights it.
--   * build previews (m_bIsHologram) get the model on their part on every pass (the game builds them as the base
--     piece and reuses them from a pool), but only when the model was loaded with its non-Nanite geometry
--     (tables.lua T.modelMesh): previews draw without Nanite, and a prop model without that geometry shows only
--     its decals and lights there (MODDING-NOTES "Build previews"). Its hidden parts (the crate's animated lid) are
--     hidden with SetHiddenInGame: the game resets a preview's visibility every frame, but not that flag.
--   * the hidden parts of placed pieces are also hidden in game (the flag the game leaves alone), checked on every pass: a placed
--     piece being moved with the build tool is its own preview and the game resets its parts' visibility (the lid showed).
--   * a preview of a game piece of the same class that the pool hands out still showing one of our models gets its
--     own model back (the part's class template), and the parts we hid shown again.
--   * decals: the engine gives a part showing a mesh with painted labels a "<part>_MeshDecals" component (the mesh's
--     "_MD" overlay). Swapping the part's model updates it when the new model has its own overlay, but otherwise
--     leaves the base's (the crate's stripes floated around the Storage Sorter's and the Trash Bin's models, 2026-12-02).
--     So from the pass after the swap on (time for the engine's update), a decal component not showing the new model's "_MD" is
--     hidden in game, with the hidden parts. Not by its visibility: that follows its part's, so the stripes were back on a sorter
--     that went from a character to its container again, which hides and shows the part (the user, 2026-12-25).
--   * swatches: the game's colour swatch (DunePlaceableBase.m_CurrentSwatchCustomization: "None", or a swatch name,
--     restored with the save; set with the Customize tool) puts a dynamic copy of the BASE's material on the part's slot 0: the
--     crate's on the Trash Bin's canister, the purifier's on the Blood Tank's barrels, which draw magenta. Live
--     2026-12-07: the six old pieces with the swatch "Watershippers Global" (4 tanks, a bin, a Call Console) were
--     magenta, every piece with "None" and every piece built since was right. A swatched placed piece gets its model's
--     own material back on every slot, checked on every pass (the swatch can change at any time; the check costs
--     nothing on the other pieces). The swatch can't colour our models: it is made for the base's.
-- RULE: valid(x) before any access to x (a null object's GetFName crashes the game; pcall can't catch it).
local L = {}

local function valid(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end
local function call(f) local ok, v = pcall(f) if ok then return v end end

L.byClass = {}      -- base class short name -> { [row] = look }
L.dressed = {}      -- actor address -> { name = full name, row = row } (addresses are only compared, never used)
L.ourModels = {}    -- base class short name -> { [mesh name] = true }: the models our previews show
L.ourHides = {}     -- base class short name -> { [part name] = true }: the parts our previews hide
L.restored = 0      -- game previews given their own model back

-- look: { row, class, model = { part, mesh (a rooted UStaticMesh), meshName, location, rotation, scale },
--         preview = true when the model may go on build previews, template = path of the part's class template,
--         hide = set }
function L.add(look)
    L.byClass[look.class] = L.byClass[look.class] or {}
    L.byClass[look.class][look.row] = look
    if look.model and look.preview then
        L.ourModels[look.class] = L.ourModels[look.class] or {}
        L.ourModels[look.class][look.model.meshName] = true
    end
    if look.hide and (look.preview or not look.model) then
        L.ourHides[look.class] = L.ourHides[look.class] or {}
        for name in pairs(look.hide) do L.ourHides[look.class][name] = true end
    end
end

local primitive
local function parts(actor)
    primitive = primitive or StaticFindObject('/Script/Engine.PrimitiveComponent')
    local list = {}
    for _, c in ipairs(call(function() return actor:K2_GetComponentsByClass(primitive) end) or {}) do
        local comp = call(function() return c:get() end)
        local name = valid(comp) and call(function() return comp:GetFName():ToString() end)
        if name then list[#list + 1] = { name = name, comp = comp } end
    end
    return list
end

local function partNamed(actor, name)
    for _, part in ipairs(parts(actor)) do if part.name == name then return part.comp end end
    return nil
end

-- The name of the mesh a part shows, or nil (no mesh, or not a static mesh part).
local function meshName(comp)
    local m = call(function() return comp.StaticMesh end)
    if not valid(m) then return nil end
    return call(function() return m:GetFName():ToString() end)
end

local function setModel(comp, m)
    local ok = call(function() return comp:SetStaticMesh(m.mesh) end) == true
    if m.location or m.rotation then
        local l, r = m.location or { 0, 0, 0 }, m.rotation or { 0, 0, 0 }
        pcall(function() comp:K2_SetRelativeLocationAndRotation({ X = l[1], Y = l[2], Z = l[3] },
            { Pitch = r[1], Yaw = r[2], Roll = r[3] }, false, {}, true) end)
    end
    if m.scale then pcall(function() comp:SetRelativeScale3D({ X = m.scale[1], Y = m.scale[2], Z = m.scale[3] }) end) end
    return ok
end

-- A part hidden in game, or shown again; the game leaves this flag alone on previews (not their visibility).
local function setHidden(comp, hidden)
    if call(function() return comp.bHiddenInGame end) ~= hidden then
        pcall(function() comp:SetHiddenInGame(hidden, true) end)
        return true
    end
    return false
end

-- A preview's hologram: the game gives slot 0 of the part the build material (a dynamic copy of
-- MI_Building_Materialization_Brush, tinted for a valid or a blocked spot) and the other slots copies of their own
-- materials, which draw opaque (the Storage Sorter's metal frame, the Trash Bin's emissive band, 2026-12-02). Every
-- slot gets slot 0's material, checked on every pass (the game rebuilds them when it reuses a preview). Only when slot
-- 0 really is the build material.
local function hologramSlots(comp)
    local holo = call(function() return comp:GetMaterial(0) end)
    if not valid(holo) then return end
    local parent = call(function() return holo.Parent end)
    local parentName = valid(parent) and call(function() return parent:GetFName():ToString() end)
    if not (parentName and parentName:find('Materialization', 1, true)) then return end
    local address = call(function() return holo:GetAddress() end)
    local n = call(function() return comp:GetNumMaterials() end) or 0
    for i = 1, n - 1 do
        local m = call(function() return comp:GetMaterial(i) end)
        if not (valid(m) and call(function() return m:GetAddress() end) == address) then
            pcall(function() comp:SetMaterial(i, holo) end)
        end
    end
end

-- The model part's decal components in `list` (parts): hidden unless they show the model's own overlay ("<mesh>_MD").
local function decals(list, look)
    local own = look.model.meshName .. '_MD'
    for _, part in ipairs(list) do
        if part.name:match('^(.-)_MeshDecals') == look.model.part then setHidden(part.comp, meshName(part.comp) ~= own) end
    end
end

-- Whether the game's colour swatch is set on a piece (its name is "None" when it is not).
local function swatched(actor)
    local swatch = call(function() return actor.m_CurrentSwatchCustomization:ToString() end)
    return swatch ~= nil and swatch ~= '' and swatch ~= 'None'
end

-- Gives every slot of the piece's model part its model's own material back (the swatch put the base's there). A part
-- showing another mesh is its mod's now (the ATM's box): left alone. True if a slot was changed.
local function ownMaterials(actor, look)
    local comp = partNamed(actor, look.model.part)
    local mesh = comp and call(function() return comp.StaticMesh end)
    if not (valid(mesh) and meshName(comp) == look.model.meshName) then return false end
    local changed = false
    for i = 0, (call(function() return comp:GetNumMaterials() end) or 0) - 1 do
        local own = call(function() return mesh:GetMaterial(i) end)
        local now = call(function() return comp:GetMaterial(i) end)
        if valid(own) and valid(now) and call(function() return now:GetAddress() ~= own:GetAddress() end) then
            pcall(function() comp:SetMaterial(i, own) end)
            changed = true
        end
    end
    return changed
end

-- The hidden parts of a placed piece (the crate's animated lid) are also hidden in game, on every pass: the Move tool makes the placed
-- piece its own preview and the game resets its parts' visibility (the user, 2026-12-13: the lid showed on a moved console and a moved
-- call console; the build tool's signals for a move were not known, so no gate: a flag already set costs one read per part). The flag is
-- the one the game leaves alone on previews. True when a part was set again after it was dressed (told once through L.log).
local function hideParts(list, look)
    local again = false
    for _, part in ipairs(list) do
        if look.hide[part.name] and setHidden(part.comp, true) then again = true end
    end
    return again
end

-- Dresses one placed piece; returns true when it looks right.
function L.dress(actor, look)
    local ok = true
    for _, part in ipairs(parts(actor)) do
        local comp = part.comp
        if look.hide and look.hide[part.name] then
            if call(function() return comp:IsVisible() end) then
                pcall(function() comp:SetVisibility(false, true) end)
                pcall(function() comp:SetCollisionEnabled(0) end)
            end
            setHidden(comp, true)
        elseif look.model and part.name == look.model.part then
            if meshName(comp) ~= look.model.meshName then ok = setModel(comp, look.model) and ok end
        end
    end
    return ok
end

-- A build preview of ours: the model on its part (again, if the game put the base's back), the hidden parts hidden.
-- True if anything changed. A piece whose model can't go on previews keeps its base's preview whole.
local function dressPreview(actor, look)
    if look.model and not look.preview then return false end
    local changed, swapped = false, false
    for _, part in ipairs(parts(actor)) do
        if look.hide and look.hide[part.name] then
            changed = setHidden(part.comp, true) or changed
        elseif look.model and part.name == look.model.part and meshName(part.comp) ~= look.model.meshName then
            swapped = setModel(part.comp, look.model) or swapped
        end
    end
    if look.model and not swapped then -- the pass after a swap: the engine's turn first
        decals(parts(actor), look)
        local comp = partNamed(actor, look.model.part)
        if comp then hologramSlots(comp) end
    end
    return changed or swapped
end

-- A preview of a game piece (handed out by the pool) still dressed as ours: its own model and its parts back.
local function restorePreview(actor, looks, ours, hides)
    for _, part in ipairs(parts(actor)) do
        if hides[part.name] or part.name:find('_MeshDecals', 1, true) then setHidden(part.comp, false) end
    end
    if not next(ours) then return end
    for _, look in pairs(looks) do
        if look.preview and look.template then
            local comp = partNamed(actor, look.model.part)
            local shown = comp and meshName(comp)
            if shown and ours[shown] then
                local template = StaticFindObject(look.template)
                local own = valid(template) and call(function() return template.StaticMesh end)
                if valid(own) then
                    pcall(function() comp:SetStaticMesh(own) end)
                    L.restored = L.restored + 1
                end
                return
            end
        end
    end
end

-- One pass over every base class. Returns how many pieces were dressed this time.
function L.pass()
    local seen, count = {}, 0
    for class, looks in pairs(L.byClass) do
        local ours = L.ourModels[class] or {}
        local hides = L.ourHides[class] or {}
        for _, actor in ipairs(call(function() return FindAllOf(class) end) or {}) do
            if valid(actor) then
                local row = call(function() return actor.m_BuildingType.Name:ToString() end)
                local look = row and looks[row]
                local hologram = call(function() return actor.m_bIsHologram end)
                if hologram == true then
                    if look then
                        if dressPreview(actor, look) then count = count + 1 end
                    elseif next(ours) or next(hides) then
                        restorePreview(actor, looks, ours, hides)
                    end
                elseif look and hologram == false then
                    local address = call(function() return actor:GetAddress() end)
                    local name = call(function() return actor:GetFullName() end)
                    if address and name then
                        seen[address] = true
                        local known = L.dressed[address]
                        if not known or known.name ~= name or known.row ~= row then
                            if L.dress(actor, look) then count = count + 1 end
                            known = nil
                            L.dressed[address] = { name = name, row = row }
                        end
                        if look.model and swatched(actor) then ownMaterials(actor, look) end
                        -- a piece without hidden parts has its decals judged once: listing the parts of every pillar on every pass costs
                        local list = (look.hide or known and not known.decals) and parts(actor)
                        if list and look.model and known then -- not in the pass of the swap: the engine's turn first
                            decals(list, look)
                            known.decals = true
                        end
                        if look.hide and hideParts(list, look) and not L.told then
                            L.told = true
                            if L.log then
                                L.log(string.format('%s: a hidden part (the lid) of a placed piece showed again and was hidden again (m_bBeingMoved %s): the game resets it while a piece is moved',
                                    tostring(row), tostring(call(function() return actor.m_bBeingMoved end))))
                            end
                        end
                    end
                end
            end
        end
    end
    for address in pairs(L.dressed) do if not seen[address] then L.dressed[address] = nil end end
    return count
end

return L
