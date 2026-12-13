-- Research (DevBridge), 2026-12-08, WRITES in mode 'refuel': ServerRefuelVehicle on a vehicle picked by class, sent with the
-- player's character next to it (G.withPlayerNear). Always prints the fuel cells in the backpack (current/capacity), the
-- vehicle's refuel rate, its chassis capacity and the distance. Header: local CLASS, MODE = 'Sandbike', 'read'|'refuel'
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local game = dofile(ROOT .. 'game.lua')
local ok, why = game.init(N)
if not ok then return 'init failed: ' .. tostring(why) end
local pc, pawn = game.player()
local ctx, cwhy = game.context(pc, pawn)
if not ctx then return 'no context: ' .. tostring(cwhy) end
local v
for _, o in ipairs(FindAllOf('DuneVehicle') or {}) do
    if o:IsValid() and o:GetClass():GetFName():ToString():find(CLASS, 1, true) then v = v or o end
end
if not v then return 'no vehicle of class ' .. CLASS end
local out = {}
local lib = StaticFindObject('/Script/DuneSandbox.Default__FuelContainerComponent_BlueprintAcessLibrary')
local fn = StaticFindObject('/Script/DuneSandbox.FuelContainerComponent_BlueprintAcessLibrary:FglGetFuelContainerComponent')
local params = N.params(fn)
for _, inv in ipairs(FindAllOf('ItemInventory') or {}) do
    local n = inv:IsValid() and inv:GetFullName() or ''
    if n:find(pawn:GetFName():ToString(), 1, true) and n:find('BackpackInventory', 1, true) then
        for _, it in ipairs(game.items(pawn, inv) or {}) do
            if it.template:find('Fuel') or it.template:lower():find('canister') then
                local raw = N.call(lib, fn, { WorldContextObject = N.ptr(pawn), InEntityId = N.pack(it.id) })
                if raw and N.u8(raw, params.ReturnValue.offset) == 0 then
                    local at = params.OutFuelContainerComponent.offset + 48
                    out[#out + 1] = string.format('cell %x (%s) x%d: %.3f / %.3f', it.id, tostring(game.itemName(it.template)), it.count, N.f32(raw, at), N.f32(raw, at + 4))
                end
            end
        end
    end
end
local p, l = pawn:K2_GetActorLocation(), v:K2_GetActorLocation()
local seated = v:GetSeatedCharacters()
out[#out + 1] = string.format('%s: %.1f m, refuel rate %s, seated %d', v:GetClass():GetFName():ToString(),
    math.sqrt((l.X - p.X) ^ 2 + (l.Y - p.Y) ^ 2 + (l.Z - p.Z) ^ 2) / 100, tostring(v.m_RefuelRate), seated and #seated or 0)
if MODE == 'refuel' then
    if seated and #seated > 0 then return 'someone sits in it: not calling\n' .. table.concat(out, '\n') end
    local done, res = game.withPlayerNear(ctx, v, function() pc:ServerRefuelVehicle(v) return 'called' end)
    out[#out + 1] = 'refuel with the player near: ' .. tostring(done) .. ' ' .. tostring(res)
end
return table.concat(out, '\n')
