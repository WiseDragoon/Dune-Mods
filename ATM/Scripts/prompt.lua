-- ATM: its prompt lines, on the game's own interaction prompts: "Use ATM" (E), "Next model" (F), "Previous model"
-- (hold E) and the game's Manage (hold F: rename it). Its name and model are the prompt's title (main.lua). The first
-- three borrow native interactions, as the Elevator, the Model Viewer and the Storage Sorter do (MODDING-NOTES,
-- "Interaction prompts", measured 2026-11-27):
--   - looking at a piece makes one interaction object per line and polls CanActivateInteraction about 10 times a
--     second; a text set on that object shows, the class default does not;
--   - PetAnimal (E; hidden by its own check, so CanActivate is forced), the native StoragePlaceableQuickDeposit (F tap;
--     chests use a Blueprint copy) and the vehicle seat EnterTurretSeat (hold E) show and complete on our pieces with
--     no effect of their own (the ATM's own storage has no slots, so the quick deposit has nowhere to put anything);
--     the Elevator's call console has used PetAnimal for E since 0.1.
--   - ATM 0.1.0 borrowed PlayShigawireReel for E; 0.2.0 moved to PetAnimal on the guess that the reel made the
--     "console sound" the user heard. That sound was the game's ambient hum near the terminal models (game.lua), not
--     the reel; PetAnimal works as well and stayed.
-- Those mods hook the same functions for their own pieces; each mod only answers for its own, so all can run.
local P = {}

P.CLASSES = {
    use = '/Script/DuneSandbox.PetAnimalInteraction',
    next = '/Script/DuneSandbox.StoragePlaceableQuickDepositInteraction',
    previous = '/Script/DuneSandbox.EnterTurretSeatInteraction',
    manage = '/Game/Dune/Characters/Player/Interactions/Objects/BP_OpenPlaceableGUISecondaryInteraction.BP_OpenPlaceableGUISecondaryInteraction_C',
}
P.LINES = { 'use', 'next', 'previous', 'manage' }
P.TEXT = { use = 'Use ATM', next = 'Next model', previous = 'Previous model' }

local function call(f)
    local ok, v = pcall(f)
    if ok then return v end
    return nil
end

local function valid(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end

-- A line's interaction class, or nil. Manage is a Blueprint and may need loading.
function P.class(name)
    local path = P.CLASSES[name]
    local k = StaticFindObject(path)
    if not valid(k) and name == 'manage' then
        call(function() LoadAsset(path:match('^(.*)%.')) end)
        k = StaticFindObject(path)
    end
    if valid(k) then return k end
    return nil
end

-- The classes of P.LINES, or nil if one is missing.
function P.classes()
    local list = {}
    for i, name in ipairs(P.LINES) do
        list[i] = P.class(name)
        if not list[i] then return nil end
    end
    return list
end

-- o.isOurs(actor) -> true for an ATM; o.onUse(line, actor) runs when the player completes one of our lines on an ATM;
-- o.log(text). Returns false if a borrowed class is missing (the ATM then keeps the game's prompt).
function P.install(o)
    local slots = {}
    for _, name in ipairs({ 'use', 'next', 'previous' }) do
        local k = P.class(name)
        if not k then return false end
        slots[k:GetAddress()] = name
    end
    -- line name, interaction, target when self is one of our lines on an ATM; nil otherwise
    local function ours(self)
        local i = call(function() return self:get() end)
        if not valid(i) then return nil end
        local name = slots[call(function() return i:GetClass():GetAddress() end) or 0]
        if not name then return nil end
        local t = call(function() return i:GetTargetActor() end)
        if not (valid(t) and o.isOurs(t)) then return nil end
        return name, i, t
    end
    RegisterHook('/Script/DuneSandbox.Interaction:CanActivateInteraction', function() end, function(self)
        local name, i = ours(self)
        if not name then return nil end
        local text = P.TEXT[name]
        if call(function() return i.m_DisplayName:ToString() end) ~= text then
            call(function() i.m_DisplayName = FText(text) end)
        end
        return true
    end)
    RegisterHook('/Script/DuneSandbox.Interaction:OnCompleteInteraction', function() end, function(self)
        local name, _, t = ours(self)
        if name then
            local ok, err = pcall(o.onUse, name, t)
            if not ok and o.log then o.log('prompt error: ' .. tostring(err)) end
        end
        return nil
    end)
    return true
end

return P
