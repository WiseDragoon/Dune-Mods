-- Research (DevBridge), step 2 on the test chairs: three prompts, E "Call the elevator (test)", F-tap "Down (test)",
-- hold-F Manage. The two borrowed interactions (unused native classes) get our text and input on their class
-- defaults, and CanActivateInteraction is forced to true only for them on a test chair. OnCompleteInteraction on
-- them is logged ("executed ..."). Runtime only. Install: tools/bridge.sh Elevator/research/chair_experiment2.lua
local FILE = 'Z:/home/wisedragoon/Downloads/Mods/Dune/Dune Launcher/Mods/DevBridge/bridge/interaction_log.txt'
local function persist(line)
    local f = io.open(FILE, 'a')
    if f then f:write(os.date('!%H:%M:%S ') .. line .. '\n'); f:close() end
end

local CALL = StaticFindObject('/Script/DuneSandbox.PetAnimalInteraction')
local DOWN = StaticFindObject('/Script/DuneSandbox.PlayShigawireReelInteraction')
if not (valid(CALL) and valid(DOWN)) then return 'slot classes not found' end
local callCdo, downCdo = CALL:GetCDO(), DOWN:GetCDO()
callCdo.m_DisplayName = FText('Call the elevator (test)')
downCdo.m_DisplayName = FText('Down (test)')
downCdo.m_InputContext.Name = FName('InteractHoldQuickDeposit') -- the chests' F-tap
S.slotCall, S.slotDown = CALL:GetAddress(), DOWN:GetAddress()

local function onTestChair(i)
    local okc, c = pcall(function() return i:GetClass():GetAddress() end)
    if not okc or (c ~= S.slotCall and c ~= S.slotDown) then return nil end
    local okt, t = pcall(function() return i:GetTargetActor() end)
    if not (okt and valid(t) and fname(t:GetClass()) == 'BP_Choam_Chair_1_Placeable_C') then return nil end
    return c == S.slotCall and 'call' or 'down'
end

if not S.canHook then
    local ok, pre, post = pcall(RegisterHook, '/Script/DuneSandbox.Interaction:CanActivateInteraction', function() end,
        function(self)
            local i = self:get()
            if valid(i) and onTestChair(i) then return true end
            return nil
        end)
    if ok then S.canHook = { pre, post } else persist('CanActivate hook failed: ' .. tostring(pre)) end
end
if not S.doneHook then
    local ok, pre, post = pcall(RegisterHook, '/Script/DuneSandbox.Interaction:OnCompleteInteraction', function() end,
        function(self)
            local i = self:get()
            local what = valid(i) and onTestChair(i)
            if what then persist('EXECUTED ' .. what .. ' on ' .. full(i:GetTargetActor())) end
        end)
    if ok then S.doneHook = { pre, post } else persist('OnComplete hook failed: ' .. tostring(pre)) end
end

-- Re-apply the chair lists with all three prompts.
local manage
for _, c in ipairs(FindAllOf('InteractableBaseComponent') or {}) do
    if valid(c) then pcall(function() c.m_InteractionList:ForEach(function(_, e)
        local k = e:get()
        if valid(k) and fname(k) == 'BP_OpenPlaceableGUISecondaryInteraction_C' then manage = k end
    end) end) end
    if manage then break end
end
local n = 0
for _, a in ipairs(FindAllOf('BP_Choam_Chair_1_Placeable_C') or {}) do
    if valid(a) and not a.bHidden and not a.m_bIsHologram and valid(a.m_InteractionsComponent) then
        local list = a.m_InteractionsComponent.m_InteractionList
        list:Empty()
        list[1] = CALL
        list[2] = DOWN
        list[3] = manage
        S.chairDone[a:GetAddress()] = true
        n = n + 1
    end
end
persist('chair experiment 2 applied to ' .. n .. ' chair(s)')
return 'chair experiment 2 on ' .. n .. ' chair(s); call/down slots set, CanActivate forced for test chairs'
