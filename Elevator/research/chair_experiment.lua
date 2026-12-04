-- Research (DevBridge): turn every placed CHOAM Chair into a test call console, to check in game that
--   1. the prompt header can be set per object (m_InteractableDisplayName = "Floor 2 (test)"),
--   2. a prompt line can get our own text (an unused native interaction class, PetAnimalInteraction, renamed on its
--      class default: "Call the elevator (test)", on E),
--   3. the real Manage (hold F) opens General Settings with the rename box on a chair, and where the name lands.
-- Runtime only: nothing here is saved. Install: tools/bridge.sh Elevator/research/chair_experiment.lua
-- Report: tools/bridge.sh -e 'return S.chairs()'
local CHAIR = 'BP_Choam_Chair_1_Placeable_C'
local CALL = '/Script/DuneSandbox.PetAnimalInteraction'
local FILE = 'Z:/home/wisedragoon/Downloads/Mods/Dune/Dune Launcher/Mods/DevBridge/bridge/interaction_log.txt'

local function persist(line)
    local f = io.open(FILE, 'a')
    if f then f:write(os.date('!%H:%M:%S ') .. line .. '\n'); f:close() end
end

-- The Manage class: found from any chest that uses it (its asset path is not known for sure).
local function manageClass()
    for _, c in ipairs(FindAllOf('InteractableBaseComponent') or {}) do
        local found
        if valid(c) then
            pcall(function() c.m_InteractionList:ForEach(function(_, e)
                local k = e:get()
                if valid(k) and fname(k) == 'BP_OpenPlaceableGUISecondaryInteraction_C' then found = k end
            end) end)
        end
        if found then return found end
    end
end

S.chairDone = S.chairDone or {}
S.chairNames = S.chairNames or {}

local function apply()
    local call = StaticFindObject(CALL)
    local cdo = StaticFindObject('/Script/DuneSandbox.Default__PetAnimalInteraction')
    local manage = manageClass()
    if not (valid(call) and valid(cdo) and valid(manage)) then return end
    for _, a in ipairs(FindAllOf(CHAIR) or {}) do
        if valid(a) and not a.m_bIsHologram and not a.bHidden then
            local key = a:GetAddress()
            local comp = a.m_InteractionsComponent
            if valid(comp) and not S.chairDone[key] then
                cdo.m_DisplayName = FText('Call the elevator (test)')
                comp.m_InteractableDisplayName = FText('Floor 2 (test)')
                local list = comp.m_InteractionList
                list:Empty()
                list[1] = call
                list[2] = manage
                S.chairDone[key] = true
                persist('chair experiment applied to ' .. full(a))
            end
            local name = ''
            pcall(function() name = a.m_PlaceableDisplayCustomName:ToString() end)
            local header = ''
            pcall(function() header = comp.m_InteractableDisplayName:ToString() end)
            local seen = name .. ' | ' .. header
            if S.chairNames[key] ~= seen then
                S.chairNames[key] = seen
                persist('chair ' .. fname(a) .. ' custom name "' .. name .. '" header "' .. header .. '"')
            end
        end
    end
end

if not S.chairLoop then
    S.chairLoop = LoopInGameThreadWithDelay(1000, function()
        local ok, err = pcall(apply)
        if not ok then log('chair experiment: ' .. tostring(err)) end
    end)
end

function S.chairs()
    for k, v in pairs(S.chairNames) do print(string.format('%x  %s', k, v)) end
    return 'chairs seen: ' .. (function() local n = 0 for _ in pairs(S.chairNames) do n = n + 1 end return n end)()
end

return 'chair experiment running (every placed CHOAM Chair becomes a test console)'
