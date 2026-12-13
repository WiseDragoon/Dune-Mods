-- Portals research probe 31 (DevBridge, READ-ONLY): the parameter layout of DuneTravelApi:RequestTravelByDestination (name, kind, offset, size, flags of each parameter) and the
-- struct/enum behind the interesting ones. Calls nothing.   tools/bridge.sh Portals/research/probe31_request_layout.lua
local ROOT = 'Z:/home/wisedragoon/Downloads/Mods/Dune/Dune Launcher/Mods/Portals'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local fn = try(function() return StaticFindObject('/Script/DuneSandbox.DuneTravelApi:RequestTravelByDestination') end)
if not valid(fn) then return 'function not found' end
local rows = {}
fn:ForEachProperty(function(p)
    local size, flags = N.layout(p)
    local kind = p:GetClass():GetFName():ToString()
    local extra = ''
    if kind == 'StructProperty' then extra = ' struct ' .. tostring(try(function() return p:GetStruct():GetFName():ToString() end)) end
    rows[#rows + 1] = { off = p:GetOffset_Internal(), text = string.format('  @%-3d %-26s %-18s size %-3s flags 0x%X%s', p:GetOffset_Internal(), p:GetFName():ToString(), kind, tostring(size), flags or 0, extra) }
end)
table.sort(rows, function(a, b) return a.off < b.off end)
print('RequestTravelByDestination, parameter block ' .. tostring(N.size(fn, 'params')) .. ' bytes:')
for _, r in ipairs(rows) do print(r.text) end
return #rows .. ' parameters'
