-- Portals research probe 39 (DevBridge, READ-ONLY): the memory layout of an Interaction object, to build a fresh EnterVehicleInteraction for any vehicle. Prints the offset and size
-- of every property of Interaction (and of EnterVehicleInteraction), the raw 16 bytes of m_Target of the surviving instance next to its target's address (an interface pointer is
-- the object's address plus a fixed offset), and the first bytes of m_CachedInteractionData. Reads memory only (NativeRead).
--   tools/bridge.sh Portals/research/probe39_interaction_layout.lua
local ROOT = 'Z:/home/wisedragoon/Downloads/Mods/Dune/Dune Launcher/Mods/Portals'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function fname(o) return valid(o) and try(function() return o:GetFName():ToString() end) or '?' end
if not N.available() then return 'native helper missing' end
local o
for _, c in ipairs(FindAllOf('EnterVehicleInteraction') or {}) do if valid(c) then o = c end end
if not valid(o) then return 'no live EnterVehicleInteraction' end
local target = try(function() return o:GetTargetActor() end)
local base = o:GetAddress()
print(string.format('object %s at 0x%x, target %s at 0x%x', fname(o), base, fname(target), valid(target) and target:GetAddress() or 0))
local offsets = {}
local c = o:GetClass()
local depth = 0
while valid(c) and depth < 4 do
    depth = depth + 1
    print('# ' .. fname(c))
    pcall(function()
        c:ForEachProperty(function(p)
            local size, flags = N.layout(p)
            local off = try(function() return p:GetOffset_Internal() end)
            offsets[fname(p)] = { off = off, size = size }
            print(string.format('   %-36s offset 0x%03x size %s %s', fname(p), tonumber(off) or -1, tostring(size), tostring(try(function() return p:GetClass():GetFName():ToString() end))))
        end)
    end)
    c = try(function() return c:GetSuperStruct() end)
end
local m = offsets.m_Target
if m and m.off then
    local bytes = N.read(base + m.off, 16)
    if bytes then
        local obj, iface = N.u64(bytes, 0), N.u64(bytes, 8)
        print(string.format('m_Target raw: object 0x%x, interface pointer 0x%x, difference %d; target actor address 0x%x', obj, iface, iface - obj, valid(target) and target:GetAddress() or 0))
    else
        print('m_Target could not be read')
    end
end
local d = offsets.m_CachedInteractionData
if d and d.off then
    local bytes = N.read(base + d.off, math.min(d.size or 64, 128))
    if bytes then print('m_CachedInteractionData (' .. tostring(d.size) .. ' bytes) first bytes: ' .. N.hex(bytes)) end
end
local pl = offsets.m_Payload
if pl and pl.off then
    local bytes = N.read(base + pl.off, 16)
    if bytes then print('m_Payload raw: ' .. N.hex(bytes)) end
end
return 'done'
