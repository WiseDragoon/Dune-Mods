-- Station 1.0 (dune-mods). The canonical copy is shared/station.lua; WiseCore carries it in Scripts/shared and a mod loads it with
-- dofile(NativeSharedFolder() .. '/station.lua'). What every buildable station of ours does: find its placed pieces, tell whether its
-- base gives it power, put its own lines on the game's prompt, and show a message on screen. The Landsraad Hotline uses it. The ATM,
-- the Elevator, the Model Viewer, the Storage Sorter and Portals carry their own older versions, which go at each mod's next change.
-- RULE: check valid(o) before using any object from a property or a lookup (a method call on a null object crashes the game, and pcall
-- cannot catch that).
local S = {}

local function call(f) local ok, v = pcall(f) if ok then return v end end
local function valid(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end
local function nameOf(o) return valid(o) and call(function() return o:GetFName():ToString() end) or nil end

-- ---- the placed pieces ----------------------------------------------------------------------------------------------
-- WiseCore pieces share their base's game class; the building type (the row) tells which piece one is.
function S.isPiece(actor, class, row)
    return nameOf(valid(actor) and call(function() return actor:GetClass() end)) == class
        and call(function() return actor.m_BuildingType.Name:ToString() end) == row
end

-- The placed pieces of a row: { actor, id (the entity's, else the actor's address), x, y, z, yaw } each. The build preview (m_bIsHologram)
-- and the hidden copies the game makes (at the world's origin, with no entity and no base) are left out.
function S.placed(class, row)
    local list = {}
    for _, a in ipairs(call(function() return FindAllOf(class) end) or {}) do
        if S.isPiece(a, class, row) and not call(function() return a.m_bIsHologram end) and not call(function() return a.bHidden end) then
            local entity = call(function() return a.EntityId.m_Id end)
            local totem = call(function() return a.m_TotemOwnerEntityId.m_Id end)
            local l = call(function() return a:K2_GetActorLocation() end)
            local r = call(function() return a:K2_GetActorRotation() end)
            if l and r and ((entity and entity ~= 0) or (totem and totem ~= 0)) then
                list[#list + 1] = { actor = a, id = entity and entity ~= 0 and entity or call(function() return a:GetAddress() end),
                    x = l.X, y = l.Y, z = l.Z, yaw = r.Yaw }
            end
        end
    end
    return list
end

-- The name given in Manage, or nil when never renamed (the game keeps "##<row>" until then).
function S.customName(actor)
    local s = call(function() return actor.m_PlaceableDisplayCustomName:ToString() end) or ''
    if s == '' or s:sub(1, 2) == '##' then return nil end
    return s
end

-- Whether a piece that draws power has it: true, or false and why: 'off' (switched off in Manage) or 'short' (the power circuits of its
-- base produce less than they consume; BP_Totem_C.m_PowerCircuits, read 2026-12-11).
function S.powered(actor)
    if call(function() return actor:IsPlaceableOn() end) == false then return false, 'off' end
    local base = call(function() return actor.m_TotemOwnerEntityId.m_Id end)
    for _, t in ipairs(base and call(function() return FindAllOf('DunePlaceableTotem') end) or {}) do
        if valid(t) and call(function() return t.EntityId.m_Id end) == base then
            local circuits = call(function() return t.m_PowerCircuits end)
            local produced, consumed = 0, 0
            for i = 1, circuits and call(function() return #circuits end) or 0 do
                produced = produced + (call(function() return circuits[i].m_TotalPowerProduction end) or 0)
                consumed = consumed + (call(function() return circuits[i].m_TotalPowerConsumption end) or 0)
            end
            if produced < consumed then return false, 'short' end
        end
    end
    return true
end

-- ---- the prompt -----------------------------------------------------------------------------------------------------
-- A piece's own lines on the game's interaction prompt, by borrowing native interactions (MODDING-NOTES "Interaction prompts", measured
-- 2026-11-27): looking at a piece makes one interaction object per line and polls CanActivateInteraction about 10 times a second; a
-- text set on that object shows. These three show and complete on our pieces with no effect of their own; Manage is the game's.
-- Several mods hook the same functions: each only answers for its own pieces, so all can run.
S.KEYS = {
    e = '/Script/DuneSandbox.PetAnimalInteraction',                     -- E
    f = '/Script/DuneSandbox.StoragePlaceableQuickDepositInteraction',  -- F
    holdE = '/Script/DuneSandbox.EnterTurretSeatInteraction',           -- hold E
    manage = '/Game/Dune/Characters/Player/Interactions/Objects/BP_OpenPlaceableGUISecondaryInteraction.BP_OpenPlaceableGUISecondaryInteraction_C', -- hold F
}

local function interaction(key) -- its class, or nil. Manage is a Blueprint and may need loading
    local path = S.KEYS[key]
    local k = call(function() return StaticFindObject(path) end)
    if not valid(k) and key == 'manage' then
        call(function() LoadAsset(path:match('^(.*)%.')) end)
        k = call(function() return StaticFindObject(path) end)
    end
    if valid(k) then return k end
end

-- o.keys: the lines in order ({ 'e', 'f', 'holdE', 'manage' }); o.isOurs(actor); o.text(key, actor) -> the line's text; o.onUse(key, actor)
-- runs when the player completes a line; o.log(text). Returns the prompt, or nil when a borrowed class is missing.
function S.prompt(o)
    local P, slots = {}, {}
    for _, key in ipairs(o.keys) do
        if key ~= 'manage' then
            local k = interaction(key)
            if not k then return nil end
            slots[k:GetAddress()] = key
        end
    end
    local function ours(self) -- the key, the interaction and its target, when it is one of our lines on one of our pieces
        local i = call(function() return self:get() end)
        local key = valid(i) and slots[call(function() return i:GetClass():GetAddress() end) or 0]
        if not key then return nil end
        local t = call(function() return i:GetTargetActor() end)
        if not (valid(t) and o.isOurs(t)) then return nil end
        return key, i, t
    end
    RegisterHook('/Script/DuneSandbox.Interaction:CanActivateInteraction', function() end, function(self)
        local key, i, t = ours(self)
        if not key then return nil end
        local text = call(function() return o.text(key, t) end) or ''
        if call(function() return i.m_DisplayName:ToString() end) ~= text then call(function() i.m_DisplayName = FText(text) end) end
        return true
    end)
    RegisterHook('/Script/DuneSandbox.Interaction:OnCompleteInteraction', function() end, function(self)
        local key, _, t = ours(self)
        if key then
            local ok, err = pcall(o.onUse, key, t)
            if not ok then o.log('prompt error: ' .. tostring(err)) end
        end
        return nil
    end)
    -- Puts the lines on a placed piece, with room for all of them before the game folds them into its wheel. Only for a piece that stands:
    -- Manage's class is not loaded in a map without a base, and a miss costs 28 ms.
    function P.apply(actor)
        local classes = {}
        for n, key in ipairs(o.keys) do
            classes[n] = interaction(key)
            if not classes[n] then return false end
        end
        local comp = call(function() return actor.m_InteractionsComponent end)
        local list = valid(comp) and call(function() return comp.m_InteractionList end)
        if not list then return false end
        local same = call(function() return list:GetArrayNum() end) == #classes
        for n, k in ipairs(classes) do
            local cur = same and (call(function() return list[n]:get() end) or call(function() return list[n] end))
            same = same and valid(cur) and cur:GetAddress() == k:GetAddress()
        end
        if not same then
            list:Empty()
            for n, k in ipairs(classes) do list[n] = k end
        end
        if (call(function() return comp.m_MaxNumInteractionsWithoutWheel end) or 0) < #classes then
            call(function() comp.m_MaxNumInteractionsWithoutWheel = #classes end)
        end
        return true
    end
    return P
end

-- The box the player looks at for the prompt (the base's InteractionsComponentAutoBoxCollision, a child of its interactions component),
-- around box = { center = {x,y,z}, half = {x,y,z} } in the piece's frame. True when done.
function S.fitPromptBox(actor, b)
    local class = call(function() return StaticFindObject('/Script/Engine.BoxComponent') end)
    local box
    for _, e in ipairs(valid(class) and call(function() return actor:K2_GetComponentsByClass(class) end) or {}) do
        local c = call(function() return e:get() end) or e
        if not box and nameOf(c) == 'InteractionsComponentAutoBoxCollision' then box = c end
    end
    if not box then return false end
    local parent = call(function() return box:GetAttachParent() end)
    local p = valid(parent) and call(function() return parent.RelativeLocation end)
    local px, py, pz = p and p.X or 0, p and p.Y or 0, p and p.Z or 0
    call(function() box:SetBoxExtent({ X = b.half.x, Y = b.half.y, Z = b.half.z }, true) end)
    call(function()
        box:K2_SetRelativeLocationAndRotation({ X = b.center.x - px, Y = b.center.y - py, Z = b.center.z - pz }, { Pitch = 0, Yaw = 0, Roll = 0 },
            false, {}, false)
    end)
    return true
end

-- ---- messages -------------------------------------------------------------------------------------------------------
-- Shows text on screen as a Communinet message (the storm warnings' feed; MODDING-NOTES, "Showing text on screen").
function S.message(text)
    local comm = call(function() return FindFirstOf('CommuninetComponent') end)
    if not valid(comm) then return false end
    return call(function()
        comm:ClientCommuninetMessage({ Name = FName('DACNotification') }, { Name = FName('WeatherChannel') }, {}, os.time(), {}, { text })
        return true
    end) == true
end

return S
