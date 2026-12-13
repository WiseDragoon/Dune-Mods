-- Research probe (DevBridge, reads only), 2026-12-08: every vehicle fuel cell in every loaded inventory, with its current and
-- capacity amounts: inventory name, slot, item id, count, amount. Totals per inventory. For the refuel-source tests.
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local game = dofile(ROOT .. 'game.lua')
local ok, why = game.init(N)
if not ok then return 'init failed: ' .. tostring(why) end
local pc, pawn = game.player()
local lib = StaticFindObject('/Script/DuneSandbox.Default__FuelContainerComponent_BlueprintAcessLibrary')
local fn = StaticFindObject('/Script/DuneSandbox.FuelContainerComponent_BlueprintAcessLibrary:FglGetFuelContainerComponent')
local params = N.params(fn)
local at = params.OutFuelContainerComponent.offset + 48
local out, total, seen = {}, 0, {}
for _, inv in ipairs(FindAllOf('ItemInventory') or {}) do
    if inv:IsValid() then
        local path = inv:GetFullName()
        local items = game.items(pawn, inv)
        for _, it in ipairs(items or {}) do
            local nm = tostring(game.itemName(it.template))
            if nm:find('Vehicle Fuel Cell', 1, true) and not seen[it.id] then
                seen[it.id] = true
                local raw = N.call(lib, fn, { WorldContextObject = N.ptr(pawn), InEntityId = N.pack(it.id) })
                local cur, cap = -1, -1
                if raw and N.u8(raw, params.ReturnValue.offset) == 0 then cur, cap = N.f32(raw, at), N.f32(raw, at + 4) end
                total = total + 1
                out[#out + 1] = string.format('%-26s x%-3d %8.3f / %-6g slot %-3d id %x  in %s', nm, it.count, cur, cap, it.slot, it.id, path:match('([%w_%.]+)$') and path:gsub('^%S+ ', ''):sub(-90) or path)
            end
        end
    end
end
table.insert(out, 1, total .. ' stack(s) of vehicle fuel cells')
return table.concat(out, '\n')
