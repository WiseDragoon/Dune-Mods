-- Research (DevBridge), step 3 on the test chairs: [Pet = E "Call the elevator (test)", native Quick Deposit =
-- F-tap "Down (test)", Manage = hold F]. Texts are written on the per-look objects (class defaults do not reach them),
-- lines before the wheel raised to 3, payload events logged with their bytes (to find where a rename travels).
-- Runtime only. Install: tools/bridge.sh Elevator/research/chair_experiment3.lua
local FILE = 'Z:/home/wisedragoon/Downloads/Mods/Dune/Dune Launcher/Mods/DevBridge/bridge/interaction_log.txt'
local function persist(line)
    local f = io.open(FILE, 'a')
    if f then f:write(os.date('!%H:%M:%S ') .. line .. '\n'); f:close() end
end

local CALL = StaticFindObject('/Script/DuneSandbox.PetAnimalInteraction')
local DOWN = StaticFindObject('/Script/DuneSandbox.StoragePlaceableQuickDepositInteraction')
if not (valid(CALL) and valid(DOWN)) then return 'slot classes not found' end
S.slotCall, S.slotDown = CALL:GetAddress(), DOWN:GetAddress()
S.texts = { [S.slotCall] = 'Call the elevator (test)', [S.slotDown] = 'Down (test)' }

-- Replace step 2's CanActivate hook: force true for our slots on a test chair, and write the per-look text once.
if S.canHook then pcall(UnregisterHook, '/Script/DuneSandbox.Interaction:CanActivateInteraction', S.canHook[1], S.canHook[2]); S.canHook = nil end
S.textDone = {}
local ok, pre, post = pcall(RegisterHook, '/Script/DuneSandbox.Interaction:CanActivateInteraction', function() end,
    function(self)
        local i = self:get()
        if not valid(i) then return nil end
        local okc, c = pcall(function() return i:GetClass():GetAddress() end)
        if not okc or not S.texts[c] then return nil end
        local okt, t = pcall(function() return i:GetTargetActor() end)
        if not (okt and valid(t) and fname(t:GetClass()) == 'BP_Choam_Chair_1_Placeable_C') then return nil end
        local key = i:GetAddress()
        if not S.textDone[key] then
            S.textDone[key] = true
            i.m_DisplayName = FText(S.texts[c])
            persist('per-look text set on ' .. fname(i) .. ' context=' .. i.m_InputContext.Name:ToString())
        end
        return true
    end)
if ok then S.canHook = { pre, post } else persist('CanActivate hook failed: ' .. tostring(pre)) end

-- Payload events: where does a rename go?
S.payHooks = S.payHooks or {}
for _, fn in ipairs({ 'SetPayload', 'OnReceiveConfirm', 'OnReceiveCancel' }) do
    local path = '/Script/DuneSandbox.Interaction:' .. fn
    if not S.payHooks[path] then
        local okh, p1, p2 = pcall(RegisterHook, path, function(self, payload)
            local bytes, text = {}, {}
            pcall(function()
                payload:get():ForEach(function(_, b)
                    local v = b:get()
                    bytes[#bytes + 1] = string.format('%02x', v)
                    text[#text + 1] = (v >= 32 and v < 127) and string.char(v) or '.'
                end)
            end)
            local i = self:get()
            local target = '?'
            pcall(function() target = full(i:GetTargetActor()) end)
            persist(string.format('PAYLOAD %s on %s by %s: %d bytes [%s] "%s"', fn, target, valid(i) and fname(i:GetClass()) or '?',
                #bytes, table.concat(bytes, ' '), table.concat(text)))
        end, function() end)
        if okh then S.payHooks[path] = { p1, p2 } else persist('payload hook failed ' .. path .. ': ' .. tostring(p1)) end
    end
end

-- Lists on the test chairs, and room for three lines before the wheel.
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
        local comp = a.m_InteractionsComponent
        comp.m_MaxNumInteractionsWithoutWheel = 3
        local list = comp.m_InteractionList
        list:Empty()
        list[1] = CALL
        list[2] = DOWN
        list[3] = manage
        S.chairDone[a:GetAddress()] = true
        n = n + 1
    end
end
persist('chair experiment 3 applied to ' .. n .. ' chair(s)')
return 'chair experiment 3 on ' .. n .. ' chair(s)'
