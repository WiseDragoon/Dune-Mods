-- Research helper (loaded by probes with dofile): prints a struct's reflected fields, with their values when bytes
-- are given. Only kind-safe getters: N.kind (GetStruct on struct properties only), GetFName, GetOffset_Internal.
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/native.lua')
local D = {}

local function f3(v) return string.format('%.3f', v) end
local VALUE = {
    IntProperty = N.i32, UInt32Property = N.u32, Int64Property = N.i64, UInt64Property = N.u64,
    Int16Property = function(b, o) return (string.unpack('<i2', b, o + 1)) end,
    UInt16Property = N.u16, ByteProperty = N.u8, Int8Property = N.u8, EnumProperty = N.u8, BoolProperty = N.u8,
    FloatProperty = function(b, o) return f3(N.f32(b, o)) end,
    DoubleProperty = function(b, o) return f3((string.unpack('<d', b, o + 1))) end,
    NameProperty = function(b, o) return N.name(b, o) end,
    ObjectProperty = function(b, o) return string.format('0x%x', N.u64(b, o)) end,
    ArrayProperty = function(b, o) local a = N.array(b, o) return string.format('array %d/%d at 0x%x', a.count, a.max, a.data) end,
    StrProperty = function(b, o)
        local a = N.array(b, o)
        if a.count <= 0 or a.count > 256 then return '""' end
        local w = N.read(a.data, a.count * 2)
        return w and ('"' .. (w:gsub('\0', '')) .. '"') or '(unreadable)' -- UTF-16 text, ASCII part
    end,
}

-- out(line) for every field of struct (a UScriptStruct object), recursing depth levels into struct fields. With
-- bytes, base is the struct's offset in them and values are shown.
function D.fields(struct, out, bytes, base, depth, indent)
    base, depth, indent = base or 0, depth or 1, indent or '  '
    local any = false
    struct:ForEachProperty(function(p)
        any = true
        local kind, inner = N.kind(p)
        local at = base + p:GetOffset_Internal()
        local name = p:GetFName():ToString()
        if inner then
            out(string.format('%s%s (%s, %s bytes) @%d', indent, name, inner:GetFName():ToString(),
                tostring(N.size(inner, 'struct')), at))
            if depth > 0 then D.fields(inner, out, bytes, at, depth - 1, indent .. '  ') end
        else
            local show = ''
            if bytes then
                local f = VALUE[kind]
                local ok, v = pcall(function() return f and f(bytes, at) or N.hex(bytes:sub(at + 1, at + 8)) end)
                show = ' = ' .. tostring(ok and v or '?')
            end
            out(string.format('%s%s %s @%d%s', indent, name, kind, at, show))
        end
    end)
    if not any and bytes then -- an opaque struct (no reflected fields): its bytes
        local size = N.size(struct, 'struct') or 8
        out(indent .. '(opaque) ' .. N.hex(bytes:sub(base + 1, base + size)))
    end
end

return D
