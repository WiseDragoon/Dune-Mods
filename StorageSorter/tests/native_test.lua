-- Offline checks for Scripts/native.lua's call guard: parameter layouts read from (fake) property memory, inputs
-- told from outputs by their flags, and calls refused unless every input is given with exactly its size.
--   lua5.4 StorageSorter/tests/native_test.lua      (from the repo root)
local here = arg[0]:match('^(.*)/tests/') or 'StorageSorter'
local passed, failed = 0, 0
local function check(name, cond)
    if cond then passed = passed + 1 else failed = failed + 1; print('FAIL ' .. name) end
end

-- Fake game memory: property objects at fake addresses, read through NativeRead like the real bridge.
local memory = {}
local function fakeProperty(at, name, kind, offset, size, flags, struct)
    memory[at] = string.pack('<i4i4I8I2I2i4', 1, size, flags, 0, 0, offset) -- ArrayDim .. Offset_Internal
    return {
        GetAddress = function() return at end,
        GetOffset_Internal = function() return offset end,
        GetFName = function() return { ToString = function() return name end } end,
        GetClass = function() return { GetFName = function() return { ToString = function() return kind end } end } end,
        GetStruct = function() return struct end,
    }
end
local calls = {}
_G.NativeBridgeVersion = function() return 4 end
_G.NativeSize = function(at, kind) return kind == 1 and 64 or nil end
_G.NativeRead = function(at, n)
    local blob = memory[at - 0x38]
    if not blob then return nil end
    return blob:sub(1, n)
end
_G.NativeCall = function(object, fn, patches)
    calls[#calls + 1] = { object = object, fn = fn, patches = patches }
    return string.rep('\0', 64)
end

local N = dofile(here .. '/Scripts/native.lua')
check('available', N.available())

local CONST_REF_IN, OBJECT_IN = 0x0010000008000182, 0x0010000000000082
local OUT, RETURN = 0x0010000000000180, 0x0010000000000580
local entity = { GetFName = function() return { ToString = function() return 'EntityId' end } end }
local function accessor(at, idSize)
    local props = {
        fakeProperty(1000, 'WorldContextObject', 'ObjectProperty', 0, 8, OBJECT_IN),
        fakeProperty(2000, 'InEntityId', 'StructProperty', 8, idSize, CONST_REF_IN, entity),
        fakeProperty(3000, 'OutThing', 'StructProperty', 16, 40, OUT, entity),
        fakeProperty(4000, 'ReturnValue', 'BoolProperty', 56, 1, RETURN),
    }
    return {
        GetAddress = function() return at end,
        ForEachProperty = function(_, fn) for _, p in ipairs(props) do fn(p) end end,
    }
end
local object = { GetAddress = function() return 77 end }

local fn = accessor(50, 8)
local params = N.params(fn)
check('params read', params ~= nil)
check('world is input', params.WorldContextObject.input)
check('const ref is input', params.InEntityId.input)
check('out is not input', not params.OutThing.input)
check('return is not input', not params.ReturnValue.input)
check('sizes from memory', params.InEntityId.size == 8 and params.OutThing.size == 40)
check('struct kind', params.InEntityId.kind == 'StructProperty')

local raw, why = N.call(object, fn, { WorldContextObject = N.pack(5), InEntityId = N.pack(0x1122) })
check('good call runs', raw ~= nil and #calls == 1)
check('patches carry offsets and sizes', calls[1].patches:find('0000000000000008' .. '0500000000000000', 1, true)
    and calls[1].patches:find('0000000800000008' .. '2211000000000000', 1, true))

raw, why = N.call(object, fn, { WorldContextObject = N.pack(5) })
check('missing input refused', raw == nil and why:find('InEntityId') and #calls == 1)

local wide = accessor(60, 16) -- an id struct of 16 bytes: an 8-byte id would be half-filled
raw, why = N.call(object, wide, { WorldContextObject = N.pack(5), InEntityId = N.pack(1) })
check('wrong size refused', raw == nil and why:find('16 bytes, 8 given') and #calls == 1)

raw, why = N.call(object, fn, { WorldContextObject = N.pack(5), InEntityId = N.pack(1), Nope = 'x' })
check('unknown parameter refused', raw == nil and #calls == 1)

-- A layout that disagrees with reflection (wrong member offsets) makes the function uncallable.
local liar = fakeProperty(5000, 'InEntityId', 'StructProperty', 8, 8, CONST_REF_IN, entity)
liar.GetOffset_Internal = function() return 12 end
local bad = { GetAddress = function() return 70 end, ForEachProperty = function(_, f) f(liar) end }
check('mismatched layout gives no params', N.params(bad) == nil)
raw, why = N.call(object, bad, { InEntityId = N.pack(1) })
check('mismatched layout refuses the call', raw == nil and why:find('layout') and #calls == 1)

-- Pointers into the block: encoded as offset, ffffffff, target; refused outside the block.
raw, why = N.call(object, fn, { WorldContextObject = N.pack(5), InEntityId = N.pack(1) }, { { at = 48, to = 16 } })
check('pointer patch sent', raw ~= nil and calls[#calls].patches:find('00000030ffffffff00000010', 1, true))
local before = #calls
raw, why = N.call(object, fn, { WorldContextObject = N.pack(5), InEntityId = N.pack(1) }, { { at = 60, to = 16 } })
check('pointer past the block refused', raw == nil and why:find('outside') and #calls == before)
raw, why = N.call(object, fn, { WorldContextObject = N.pack(5), InEntityId = N.pack(1) }, { { at = 16, to = 64 } })
check('pointer target past the block refused', raw == nil and #calls == before)

-- Low addresses (a null pointer plus an offset) never reach the bridge.
local reads = 0
local realRead = _G.NativeRead
_G.NativeRead = function(...) reads = reads + 1 return realRead(...) end
check('read of 0x50 refused before the bridge', N.read(0x50, 8) == nil and reads == 0)
check('read of nil refused', N.read(nil, 8) == nil and reads == 0)
check('write of 0x50 refused', N.write(0x50, 'x') == false)
_G.NativeRead = realRead

print(string.format('native_test: %d passed, %d failed', passed, failed))
os.exit(failed == 0 and 0 or 1)
