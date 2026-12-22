-- The Lua side of the native helper (WiseCore's dlls/main.dll, source WiseCore/native/bridge.hpp; DragBuild builds its own
-- copy, native/bridge.cpp). The helper registers
-- NativeRead, NativeWrite, NativeCall, NativeName and NativeSize as globals before this mod's main.lua runs. This
-- module turns them into calls by parameter name. Also loaded by research probes through DevBridge.
--
-- RULES (MODDING-NOTES, UE4SS Lua traps and "A C++ mod giving Lua native functions"):
--   - Reflection getters must match the property's kind. Here only GetFName, GetOffset_Internal, GetClass and
--     GetAddress are used (every property has them), and GetStruct on struct properties only.
--   - A native call gets a zero-filled parameter block, like UE4SS's own calls. Every input parameter must be given,
--     with exactly its size: a half-filled id made the game fault on 2026-11-28.
local N = {}

N.VERSION = 4 -- the bridge this module speaks to (NativeBridgeVersion)

-- FProperty members in this game (UE4SS.log at start-up: FProperty::ElementSize = 0x3C, ...).
local ELEMENT_SIZE, ARRAY_DIM, PROPERTY_FLAGS, OFFSET_INTERNAL = 0x3C, 0x38, 0x40, 0x4C
local CPF_CONST, CPF_PARM, CPF_OUT, CPF_RETURN = 0x2, 0x80, 0x100, 0x400

function N.available()
    local ok, v = pcall(function() return NativeBridgeVersion() end)
    return ok and v == N.VERSION
end

-- Little-endian bytes of an integer: 8 bytes (an object pointer, an id) unless n says otherwise.
function N.pack(value, n)
    n = n or 8
    return string.pack('<I' .. n, value)
end

function N.ptr(object)
    if object == nil then return N.pack(0) end
    return N.pack(object:GetAddress())
end

function N.hex(bytes)
    return (bytes:gsub('.', function(c) return string.format('%02x', c:byte()) end))
end

function N.u8(bytes, offset) return (string.unpack('<I1', bytes, offset + 1)) end
function N.u16(bytes, offset) return (string.unpack('<I2', bytes, offset + 1)) end
function N.u32(bytes, offset) return (string.unpack('<I4', bytes, offset + 1)) end
function N.i32(bytes, offset) return (string.unpack('<i4', bytes, offset + 1)) end
function N.u64(bytes, offset) return (string.unpack('<I8', bytes, offset + 1)) end
function N.i64(bytes, offset) return (string.unpack('<i8', bytes, offset + 1)) end
function N.f32(bytes, offset) return (string.unpack('<f', bytes, offset + 1)) end

-- Addresses below 64 KB are never mapped: a null pointer plus an offset. Refused here before the bridge sees them
-- (the bridge checks every page with VirtualQuery too, since a fault in a copy once escaped its guard and killed the
-- game).
local LOWEST = 0x10000

function N.read(address, length)
    if type(address) ~= 'number' or address < LOWEST then return nil end
    return NativeRead(address, length)
end

function N.write(address, bytes)
    if type(address) ~= 'number' or address < LOWEST then return false end
    return NativeWrite(address, N.hex(bytes))
end

-- A struct's or a function's size (kind 'struct' or 'params').
function N.size(object, kind) return NativeSize(object:GetAddress(), kind == 'params' and 1 or 0) end

-- An FName's text from its 8 bytes (comparison index, number) at offset in bytes.
function N.name(bytes, offset)
    return NativeName(N.u32(bytes, offset), N.u32(bytes, offset + 4))
end

-- A TArray (data pointer, count, capacity) at offset in bytes: { data, count, max }.
function N.array(bytes, offset)
    return { data = N.u64(bytes, offset), count = N.i32(bytes, offset + 8), max = N.i32(bytes, offset + 12) }
end

-- A property's kind ('StructProperty', ...), and for a struct property its struct object.
function N.kind(p)
    local kind = p:GetClass():GetFName():ToString()
    if kind == 'StructProperty' then return kind, p:GetStruct() end
    return kind
end

-- A property's size and flags, read from its memory (UE4SS's Lua has no getters for them), or nil when the read
-- does not agree with reflection.
function N.layout(p)
    local okAddress, at = pcall(function() return p:GetAddress() end)
    if not okAddress or type(at) ~= 'number' then return nil end
    local raw = NativeRead(at + ARRAY_DIM, OFFSET_INTERNAL + 4 - ARRAY_DIM)
    if not raw then return nil end
    local function field(member, fmt) return (string.unpack(fmt, raw, member - ARRAY_DIM + 1)) end
    if field(OFFSET_INTERNAL, '<i4') ~= p:GetOffset_Internal() then return nil end
    local dim, size = field(ARRAY_DIM, '<i4'), field(ELEMENT_SIZE, '<i4')
    if dim < 1 or size < 1 then return nil end
    return dim * size, field(PROPERTY_FLAGS, '<I8')
end

-- A UFunction's parameters by name: { name = { offset, size, flags, kind, input } }, from reflection (cached per
-- function address), or nil when a parameter's layout cannot be read. An input is a parameter the function reads:
-- not the return value, and not an out parameter unless const (const references are out parameters too).
local paramCache = {}
function N.params(ufunction)
    local at = ufunction:GetAddress()
    if paramCache[at] then return paramCache[at] end
    local map, bad = {}, false
    ufunction:ForEachProperty(function(p)
        local size, flags = N.layout(p)
        if not size then bad = true return end
        local isOut = flags & CPF_OUT ~= 0 and flags & CPF_CONST == 0
        map[p:GetFName():ToString()] = { offset = p:GetOffset_Internal(), size = size, flags = flags, kind = N.kind(p),
            input = flags & CPF_PARM ~= 0 and flags & CPF_RETURN == 0 and not isOut }
    end)
    if bad then return nil end
    paramCache[at] = map
    return map
end

-- Calls ufunction on object with the given inputs ({ name = bytes }), through the bridge. Every input parameter
-- must be given, with exactly its size. pointers (optional): { { at = offset, to = offset } }, each writing the
-- block's own address plus `to` at `at`, for outputs that point to themselves (the game's callers set that up).
-- Returns the parameter block after the call (bytes) and the parameters (as N.params), or nil and a reason. The
-- outputs' own memory (array data, text) stays allocated: readable, and leaked.
function N.call(object, ufunction, inputs, pointers)
    local params = N.params(ufunction)
    if not params then return nil, 'the parameter layout cannot be read' end
    local size = N.size(ufunction, 'params')
    if not size then return nil, 'the parameter size cannot be read' end
    for name, p in pairs(params) do
        local bytes = inputs[name]
        if p.input and bytes == nil then return nil, 'input ' .. name .. ' missing' end
        if bytes ~= nil and #bytes ~= p.size then
            return nil, string.format('%s takes %d bytes, %d given', name, p.size, #bytes)
        end
    end
    local patches = {}
    for name, bytes in pairs(inputs) do
        local p = params[name]
        if not p then return nil, 'no parameter ' .. tostring(name) end
        patches[#patches + 1] = string.format('%08x%08x', p.offset, #bytes) .. N.hex(bytes)
    end
    for _, ptr in ipairs(pointers or {}) do
        if ptr.at < 0 or ptr.at + 8 > size or ptr.to < 0 or ptr.to >= size then
            return nil, string.format('pointer at %d to %d is outside the %d-byte block', ptr.at, ptr.to, size)
        end
        patches[#patches + 1] = string.format('%08xffffffff%08x', ptr.at, ptr.to)
    end
    local raw = NativeCall(object:GetAddress(), ufunction:GetAddress(), table.concat(patches))
    if raw == nil then return nil, 'the call failed (see dlls/bridge.log)' end
    return raw, params
end

return N
