-- Research probe (DevBridge, reads only), 2026-12-08: the fuel cells in the player's backpack: template, count, tags, and the
-- item's FuelContainerStats (CurrentFuelAmount, FuelCapacity) read with the game's FGL accessor.
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local game = dofile(ROOT .. 'game.lua')
local ok, why = game.init(N)
if not ok then return 'init failed: ' .. tostring(why) end
local pc, pawn = game.player()
local out = {}
local lib = StaticFindObject('/Script/DuneSandbox.Default__FuelContainerStats_BlueprintAcessLibrary')
local fn = StaticFindObject('/Script/DuneSandbox.FuelContainerStats_BlueprintAcessLibrary:FglGetFuelContainerStats')
local params = N.params(fn)
for k, v in pairs(params) do out[#out + 1] = string.format('param %s offset %d size %d', k, v.offset, v.size) end
local pname = pawn:GetFName():ToString()
for _, inv in ipairs(FindAllOf('ItemInventory') or {}) do
    local n = inv:IsValid() and inv:GetFullName() or ''
    if n:find(pname, 1, true) and n:find('BackpackInventory', 1, true) then
        for _, it in ipairs(game.items(pawn, inv) or {}) do
            local d = game.item(pawn, it.id)
            local tags = table.concat(d and d.tags or {}, ',')
            if tags:find('Fuel') or it.template:find('Fuel') or it.template:lower():find('canister') then
                local stats = 'n/a'
                local outp = params.OutFuelContainerStats
                if outp then
                    local raw = N.call(lib, fn, { WorldContextObject = N.ptr(pawn), InEntityId = N.pack(it.id) })
                    if raw then stats = string.format('ret %s current %.3f capacity %.3f', tostring(N.u8(raw, params.ReturnValue.offset)), N.f32(raw, outp.offset), N.f32(raw, outp.offset + 4)) end
                end
                out[#out + 1] = string.format('%s slot %d id %x count %d name "%s" tags %s | %s', n:match('([%w_]+)$') or '?', it.slot, it.id, it.count, tostring(game.itemName(it.template)), tags, stats)
            end
        end
    end
end
return table.concat(out, '\n')
