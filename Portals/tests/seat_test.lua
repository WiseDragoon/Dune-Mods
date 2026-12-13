-- Offline test for Portals/Scripts/seat.lua against a fake game: lua5.4 Portals/tests/seat_test.lua (from the repository root).
-- The checks before anything is written or called, the 16 bytes written for m_Target, and the two calls that sit the character down.
NativeSharedFolder = function() return 'shared' end -- WiseCore's shared Lua files are the repository's shared/ folder here
local passed, failed = 0, 0
local function check(cond, what) if cond then passed = passed + 1 else failed = failed + 1 print('FAIL: ' .. what) end end

local nextAddress = 0x10000
local function object(t)
    t.IsValid = t.IsValid or function(self) return not self.gone end
    nextAddress = nextAddress + 0x1000
    t.address = t.address or nextAddress
    t.GetAddress = t.GetAddress or function(self) return self.address end
    return t
end

-- ---- the fake game ----------------------------------------------------------------------------------------------------------------
local TABLE = 0x6ffffa0385e8
local memory = {}       -- address -> 8 bytes
local writes = {}       -- { address, bytes } of every native write
local constructed = {}
local character = object({ GetFName = function() return { ToString = function() return 'Character' end } end })
local compClass = object({})
local component
local interactionCls
local function newVehicle(seated)
    local v = object({})
    v.GetSeatedCharacters = function() return seated or {} end
    component = object({ GetClass = function() return { GetFName = function() return { ToString = function() return 'InteractableVehicleComponent' end } end } end })
    component.vehicleOf = v
    v.component = component
    v.GetComponentByClass = function(self, cls) if cls == compClass then return self.component end end
    memory[component.address] = string.pack('<I8', TABLE)
    memory[component.address + 880] = string.pack('<I8', TABLE + 0x10)
    return v
end
local offsetOf = 0x128
interactionCls = object({ GetSuperStruct = function() return { IsValid = function() return true end, ForEachProperty = function(_, f)
    f({ GetFName = function() return { ToString = function() return 'm_Instigator' end } end, GetOffset_Internal = function() return 0x120 end })
    f({ GetFName = function() return { ToString = function() return 'm_Target' end } end, GetOffset_Internal = function() return offsetOf end })
end } end })
local objects = { ['/Script/DuneSandbox.InteractableVehicleComponent'] = compClass, ['/Script/DuneSandbox.EnterVehicleInteraction'] = interactionCls }
function StaticFindObject(path) return objects[path] or object({ gone = true }) end
local started, completed, completeAnswer = 0, 0, true
local targetOf
function StaticConstructObject(cls, outer)
    local inst = object({ outer = outer })
    inst.GetInstigator = function(self) return self.m_Instigator end
    inst.GetTargetActor = function(self) return targetOf(self) end
    inst.OnStartInteraction = function() started = started + 1 end
    inst.OnCompleteInteraction = function() completed = completed + 1 return completeAnswer end
    constructed[#constructed + 1] = inst
    return inst
end

local S = dofile('Portals/Scripts/seat.lua')
local native = S.native
native.available = function() return true end
native.read = function(address, n) return memory[address] and memory[address]:sub(1, n) end
native.write = function(address, bytes) writes[#writes + 1] = { address = address, bytes = bytes } return true end
-- the target the fake resolves: the vehicle whose component's address and interface address were written
targetOf = function(inst)
    for _, w in ipairs(writes) do
        if w.address == inst.address + 0x128 then
            local comp = string.unpack('<I8', w.bytes, 1)
            if comp == component.address then return component.vehicleOf end
        end
    end
end

-- ---- a good seat ------------------------------------------------------------------------------------------------------------------
local v = newVehicle()
local ok, why = S.enter(character, v)
check(ok == true and why == nil, 'an empty vehicle with the measured layout: the character is seated')
check(#writes == 1 and writes[1].address == constructed[1].address + 0x128, 'one native write, at m_Target (0x128) of the new interaction')
local comp, face = string.unpack('<I8I8', writes[1].bytes)
check(comp == component.address and face == component.address + 880, 'the 16 bytes are the component and the interface inside it (component + 880)')
check(constructed[1].outer == character and constructed[1].m_Instigator == character, 'the interaction is built with the character as its outer and its instigator')
check(started == 1 and completed == 1, 'OnStartInteraction and OnCompleteInteraction were run, once each')

-- ---- everything that must stop it ---------------------------------------------------------------------------------------------------
local function refused(what, pattern, setup)
    local before = #writes
    local startedBefore, builtBefore = started, #constructed
    local vv = newVehicle()
    if setup then setup(vv) end
    local good, reason = S.enter(character, vv)
    check(good == false and tostring(reason):find(pattern, 1, true), what .. ' (' .. tostring(reason) .. ')')
    check(#writes == before and started == startedBefore, what .. ': nothing written, nothing called')
    return builtBefore
end
refused('someone already sits in it', 'sits', function(vv) vv.GetSeatedCharacters = function() return { character } end end)
refused('no interaction component', 'no interaction component', function(vv) vv.GetComponentByClass = function() return nil end end)
refused('another component class', 'not the one measured', function(vv) vv.component.GetClass = function() return { GetFName = function() return { ToString = function() return 'Other' end } end } end end)
refused('the vtable pointer at +880 is far from the component\'s own', 'another layout', function(vv) memory[vv.component.address + 880] = string.pack('<I8', TABLE + 0x100000000) end)
refused('an empty vtable pointer', 'another layout', function(vv) memory[vv.component.address + 880] = string.pack('<I8', 0) end)
refused('unreadable memory', 'cannot be read', function(vv) memory[vv.component.address + 880] = nil end)
refused('a dead vehicle', 'not there', function(vv) vv.gone = true end)
local keep = S.native.available
native.available = function() return false end
check(S.enter(character, newVehicle()) == false and #writes == 1, 'no native helper: nothing happens')
native.available = keep
offsetOf = 0x130
refused('m_Target moved in a game update', 'another layout')
offsetOf = 0x128
completeAnswer = false
local good, reason = S.enter(character, newVehicle())
check(good == false and tostring(reason):find('did not take the seat', 1, true), 'a game that answers false to OnCompleteInteraction: not seated, and the reason says so')
completeAnswer = true
targetOf = function() return nil end
good, reason = S.enter(character, newVehicle())
check(good == false and tostring(reason):find('does not resolve', 1, true), 'an interaction that does not resolve to the vehicle: nothing is called')
check(started == 2, 'and the game was not asked in that case (only the good seat and the refused answer started it)')

print(string.format('Portals seat tests: %d checks passed%s', passed, failed > 0 and (', ' .. failed .. ' FAILED') or ''))
if failed > 0 then os.exit(1) end
return passed
