-- Research (DevBridge), 2026-12-08, WRITES: does ServerRefuelVehicle draw cells from the player's trading (staging) inventory?
-- Modes (header: local CLASS, MODE = 'TreadWheel', 'stage'|'refuel'|'stage_refuel'|'restore'; stage_refuel does both in one
-- chunk, since the real Storage Sorter sweeps stray cells out of the trading inventory within seconds):
--   stage:   cheat-moves ONE full (800/800) Large Vehicle Fuel Cell from the chest (path part 79350) into the trading inventory
--   refuel:  ServerRefuelVehicle on the vehicle, sent with the player next to it (withPlayerNear)
--   restore: cheat-moves every vehicle fuel cell in the trading inventory back into that chest
-- Refuses to stage while the trading inventory holds anything.
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local game = dofile(ROOT .. 'game.lua')
local ok, why = game.init(N)
if not ok then return 'init failed: ' .. tostring(why) end
local pc, pawn = game.player()
local ctx, cwhy = game.context(pc, pawn)
if not (ctx and ctx.staging) then return 'no context or no staging inventory: ' .. tostring(cwhy) end
local lib = StaticFindObject('/Script/DuneSandbox.Default__FuelContainerComponent_BlueprintAcessLibrary')
local fn = StaticFindObject('/Script/DuneSandbox.FuelContainerComponent_BlueprintAcessLibrary:FglGetFuelContainerComponent')
local params = N.params(fn)
local at = params.OutFuelContainerComponent.offset + 48
local function amount(id)
    local raw = N.call(lib, fn, { WorldContextObject = N.ptr(pawn), InEntityId = N.pack(id) })
    if raw and N.u8(raw, params.ReturnValue.offset) == 0 then return N.f32(raw, at), N.f32(raw, at + 4) end
end
local chest
for _, inv in ipairs(FindAllOf('ItemInventory') or {}) do
    if inv:IsValid() then
        local p = inv:GetFullName()
        if p:find('79350', 1, true) and p:find('ContainerInventory_Inner', 1, true) then chest = inv end
    end
end
if not chest then return 'the chest was not found' end
local out, CELLINV = {}, nil
local stItems = game.items(pawn, ctx.staging) or {}
if MODE == 'stage' or MODE == 'stage_refuel' then
    if #stItems > 0 then return 'the trading inventory is not empty (' .. #stItems .. ' stacks): not staging' end
    for _, it in ipairs(game.items(pawn, chest) or {}) do
        if tostring(game.itemName(it.template)):find('Vehicle Fuel Cell', 1, true) then
            local cur, cap = amount(it.id)
            if cur and cap and cur >= cap - 0.001 then
                local moved = game.move(ctx, it.id, ctx.staging)
                out[#out + 1] = string.format('moved cell %x (%.3f/%.3f) to the trading inventory: %s', it.id, cur, cap, tostring(moved))
                break
            end
        end
    end
end
if MODE == 'bag_refuel' then
    local bag
    for _, inv in ipairs(FindAllOf('ItemInventory') or {}) do
        local n = inv:IsValid() and inv:GetFullName() or ''
        if n:find(pawn:GetFName():ToString(), 1, true) and n:sub(-#'BackpackInventory.BackpackInventory_Inner') == 'BackpackInventory.BackpackInventory_Inner' then bag = inv end
    end
    if not bag then return 'no backpack found' end
    for _, src in ipairs({ ctx.staging, chest }) do
        for _, it in ipairs(game.items(pawn, src) or {}) do
            if tostring(game.itemName(it.template)):find('Vehicle Fuel Cell', 1, true) and not out.moved then
                local cur, cap = amount(it.id)
                if cur and cap and cur >= cap - 0.001 then
                    out.moved = true
                    out[#out + 1] = string.format('moved cell %x (%.3f/%.3f) to the backpack: %s', it.id, cur, cap, tostring(game.move(ctx, it.id, bag)))
                end
            end
        end
    end
    CELLINV = bag
end
if MODE == 'restore' then
    for _, it in ipairs(stItems) do
        if tostring(game.itemName(it.template)):find('Vehicle Fuel Cell', 1, true) then
            local cur = amount(it.id)
            out[#out + 1] = string.format('moving cell %x (%.3f) back to the chest: %s', it.id, cur or -1, tostring(game.move(ctx, it.id, chest)))
        end
    end
end
if MODE == 'refuel' or MODE == 'stage_refuel' or MODE == 'bag_refuel' then
    local v
    for _, o in ipairs(FindAllOf('DuneVehicle') or {}) do
        if o:IsValid() and o:GetClass():GetFName():ToString():find(CLASS, 1, true) then v = v or o end
    end
    if not v then return 'no vehicle of class ' .. CLASS end
    local seated = v:GetSeatedCharacters()
    if seated and #seated > 0 then return 'someone sits in it: not calling' end
    local done, res = game.withPlayerNear(ctx, v, function() pc:ServerRefuelVehicle(v) return 'called' end)
    out[#out + 1] = 'refuel with the player near: ' .. tostring(done) .. ' ' .. tostring(res)
end
local items = game.items(pawn, CELLINV or ctx.staging) or {}
for _, it in ipairs(items) do
    if not tostring(game.itemName(it.template)):find('Vehicle Fuel Cell', 1, true) then goto continue end
    local cur, cap = amount(it.id)
    out[#out + 1] = string.format('%s: %s x%d  %s / %s', CELLINV and 'backpack' or 'trading inventory', tostring(game.itemName(it.template)), it.count, tostring(cur), tostring(cap))
    ::continue::
end
if #out == 0 then out[#out + 1] = 'nothing to report' end
return table.concat(out, '\n')
