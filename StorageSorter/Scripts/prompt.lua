-- Storage Sorter: the sorter's prompt lines, on the game's own interaction prompts: "Choose look" (E: a window with their pictures, 2026-12-25;
-- until then E and F went through them one by one; Scripts/looks.lua), "Storage report" (hold E, 2026-11-29) and the game's Manage
-- (hold F: rename it, so a character can be called Alfred). Its name, look and status are the prompt's title
-- (main.lua). The first two borrow native interactions, as the Elevator and the Model Viewer do
-- (Elevator/Scripts/prompts.lua, measured 2026-11-27; EnterTurretSeat is a vehicle seat's hold E there):
--   - looking at a piece makes one interaction object per line and polls CanActivateInteraction about 10 times a
--     second; a text set on that object shows, the class default does not;
--   - PlayShigawireReel (E) shows and completes on our pieces with no effect of its own.
-- Those mods hook the same functions for their own pieces; each mod only answers for its own, so all can run.
local P = {}

P.CLASSES = {
    look = '/Script/DuneSandbox.PlayShigawireReelInteraction',
    report = '/Script/DuneSandbox.EnterTurretSeatInteraction',
    manage = '/Game/Dune/Characters/Player/Interactions/Objects/BP_OpenPlaceableGUISecondaryInteraction.BP_OpenPlaceableGUISecondaryInteraction_C',
}
P.LINES = { 'look', 'report', 'manage' }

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

-- o.isOurs(actor) -> true for a sorter; o.textFor(line, actor) -> the line's text there ('look' or
-- 'report'); o.onUse(line, actor) runs when the player completes one of them on a sorter; o.log(text).
-- Returns false if a borrowed class is missing (the sorter then keeps the game's prompt).
function P.install(o)
    local slots = {}
    for _, name in ipairs({ 'look', 'report' }) do
        local k = P.class(name)
        if not k then return false end
        slots[k:GetAddress()] = name
    end
    -- line name, interaction, target when self is one of our lines on a sorter; nil otherwise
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
        local name, i, t = ours(self)
        if not name then return nil end
        local text = call(function() return o.textFor(name, t) end) or 'Storage Sorter'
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

-- The game's own Quick Deposit (F tap on a chest, a Storage Container, ...: the Blueprint copy
-- BP_StoragePlaceableQuickDepositInteraction_C, or the native class), seen when the player completes it: onBefore(target actor) just before
-- the game's code runs (the game's own deposit follows about two ticks later: 2026-12-10, Scripts/park.lua), onTap(target actor) after it.
-- Nothing is changed here. Interaction:OnCompleteInteraction is called for Blueprint subclasses too (Elevator/research/
-- interaction_log.lua, 2026-11-27: seen on BP_StorageContainer_C). log(text) says an error in either.
function P.installQuickDeposit(onTap, log, onBefore)
    local function tapped(self, handler, what)
        local i = call(function() return self:get() end)
        if not valid(i) then return nil end
        local class = call(function() return i:GetClass():GetFName():ToString() end)
        if not (class and class:find('StoragePlaceableQuickDeposit', 1, true)) then return nil end
        local t = call(function() return i:GetTargetActor() end)
        if valid(t) and handler then
            local ok, err = pcall(handler, t)
            if not ok and log then log('quick deposit ' .. what .. ' error: ' .. tostring(err)) end
        end
        return nil
    end
    RegisterHook('/Script/DuneSandbox.Interaction:OnCompleteInteraction', function(self) return tapped(self, onBefore, 'before') end,
        function(self) return tapped(self, onTap, 'after') end)
    return true
end

return P
