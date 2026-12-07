-- Research (DevBridge): hooks the fuel machines' inventory handlers, runs try_refill.lua (a 1-unit round trip), and
-- reports which handlers fired; the hooks are removed afterwards.
local names = { 'OnNonCircuitGeneratorItemAdded', 'OnNonCircuitGeneratorItemRemoved', 'OnNonCircuitGeneratorItemStackSizeChanged',
    'FuelIdStateChanged', 'FuelBurningInitialTimeChanged', 'FuelBurningDurationChanged', 'OnInventoryCircuitContentChanged' }
local fired, ids = {}, {}
for _, n in ipairs(names) do
    local ok, pre, post = pcall(RegisterHook, '/Script/DuneSandbox.FuelPoweredPlaceable:' .. n, function() fired[n] = (fired[n] or 0) + 1 end)
    if ok then ids[#ids + 1] = { n, pre, post } else fired[n] = 'not hooked: ' .. tostring(pre) end
end
local r = dofile('Z:/home/wisedragoon/Git/dune-mods/StorageSorter/research/try_refill.lua')
for _, h in ipairs(ids) do pcall(UnregisterHook, '/Script/DuneSandbox.FuelPoweredPlaceable:' .. h[1], h[2], h[3]) end
local out = { r }
for _, n in ipairs(names) do out[#out + 1] = n .. ': ' .. tostring(fired[n] or 0) end
return table.concat(out, '\n')
