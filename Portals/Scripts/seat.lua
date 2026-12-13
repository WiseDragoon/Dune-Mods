-- Sits the player's character in a vehicle's driver seat, the way the game does when he holds E at it: by running the game's own EnterVehicleInteraction.
--
-- How (found live 2026-12-12, Portals/research probes 35-41): the game makes a NEW EnterVehicleInteraction object (outer: the character) every time the player holds E at a
-- vehicle, sets its m_Instigator (the character) and m_Target (the vehicle's own InteractableVehicleComponent, as an interface: the component's address and the address of
-- the interface inside it, component + 880), and runs OnStartInteraction() then OnCompleteInteraction(); in single player no server request runs. Calling those two on a
-- leftover object, and on a fresh one built here, seated the character in the vehicle: from 3.7 m and from 8 m (a vehicle outside the prompt's range), a Scout and an Assault.
-- Getting out is DunePlayerController:ServerExitVehicleSeat() (not used here).
-- The target is an interface, which Lua cannot set: its 16 bytes are written natively (WiseCore's helper). They are only written when the layout is the measured one: the
-- component is exactly an InteractableVehicleComponent, m_Target is at 0x128 in the object, the interface's vtable pointer at +880 is a pointer into the same image as the
-- component's own vtable, and the new object's GetTargetActor() comes back as the vehicle.
--
-- RULE: check valid(o) before using any object from a property or a lookup (a method call on a null object crashes UE4SS; pcall cannot catch it).
local ROOT = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/Scripts/[^/]+$')
local native = dofile(NativeSharedFolder() .. '/native.lua') -- WiseCore's (main.lua has found its folder before this loads)

local S = {}
S.native = native -- the helper's functions (tests replace them)
S.INTERACTION = '/Script/DuneSandbox.EnterVehicleInteraction'
S.COMPONENT = '/Script/DuneSandbox.InteractableVehicleComponent'
S.COMPONENT_NAME = 'InteractableVehicleComponent'
S.TARGET_OFFSET = 0x128    -- m_Target in an Interaction (probe 39)
S.INTERFACE_OFFSET = 880   -- the interface inside an InteractableVehicleComponent (the same for all six vehicle kinds: probe 40)
S.IMAGE_WINDOW = 0x40000000 -- bytes: the two vtable pointers are in the same image, which is far smaller than this

local function call(f) local ok, v = pcall(f) if ok then return v end end
local function valid(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end
local function name(o) return valid(o) and call(function() return o:GetFName():ToString() end) or '?' end

-- Is m_Target where it was measured? Read from the game's own reflection once per class object.
local function targetOffsetOk(cls)
    local found
    local super = call(function() return cls:GetSuperStruct() end)
    if valid(super) then
        pcall(function() super:ForEachProperty(function(p) if p:GetFName():ToString() == 'm_Target' then found = p:GetOffset_Internal() end end) end)
    end
    return found == S.TARGET_OFFSET
end

-- Sits `character` (the player's on-foot pawn) in the driver seat of the empty vehicle `v`. True once the game has been asked and said yes (the pawn is the vehicle a moment
-- later), or false and a sentence. Nothing is written or called unless every check passes.
function S.enter(character, v)
    if not native.available() then return false, 'the native helper of WiseCore is missing' end
    if not (valid(character) and valid(v)) then return false, 'the character or the vehicle is not there' end
    local seated = call(function() return v:GetSeatedCharacters() end)
    if seated == nil then return false, 'the vehicle\'s seats cannot be read' end
    if #seated ~= 0 then return false, 'someone already sits in it' end
    local compClass = call(function() return StaticFindObject(S.COMPONENT) end)
    local comp = valid(compClass) and call(function() return v:GetComponentByClass(compClass) end)
    if not valid(comp) then return false, 'the vehicle has no interaction component' end
    if call(function() return comp:GetClass():GetFName():ToString() end) ~= S.COMPONENT_NAME then return false, 'its interaction component is not the one measured' end
    local at = comp:GetAddress()
    local own = native.read(at, 8)
    local face = native.read(at + S.INTERFACE_OFFSET, 8)
    if not (own and face) then return false, 'the interaction component cannot be read' end
    local ownTable, faceTable = native.u64(own, 0), native.u64(face, 0)
    if ownTable < 0x10000 or faceTable < 0x10000 or math.abs(faceTable - ownTable) > S.IMAGE_WINDOW then
        return false, 'the interaction component has another layout than measured (a game update?)'
    end
    local cls = call(function() return StaticFindObject(S.INTERACTION) end)
    if not valid(cls) then return false, 'the game has no EnterVehicleInteraction' end
    if not targetOffsetOk(cls) then return false, 'EnterVehicleInteraction has another layout than measured (a game update?)' end
    local inst = call(function() return StaticConstructObject(cls, character) end)
    if not valid(inst) then return false, 'the interaction could not be built' end
    if not pcall(function() inst.m_Instigator = character end) then return false, 'the interaction\'s instigator could not be set' end
    if not native.write(inst:GetAddress() + S.TARGET_OFFSET, native.pack(at, 8) .. native.pack(at + S.INTERFACE_OFFSET, 8)) then return false, 'the interaction\'s target could not be written' end
    local who = call(function() return inst:GetInstigator() end)
    local target = call(function() return inst:GetTargetActor() end)
    if not (valid(who) and who:GetAddress() == character:GetAddress()) then return false, 'the interaction does not have the character as instigator' end
    if not (valid(target) and target:GetAddress() == v:GetAddress()) then return false, 'the interaction does not resolve to the vehicle' end
    if not pcall(function() inst:OnStartInteraction() end) then return false, 'the game refused to start the interaction' end
    local done = call(function() return inst:OnCompleteInteraction() end)
    if done ~= true then return false, 'the game did not take the seat' end
    return true
end

return S
