-- Gate 1, the copy under our own name: it is not in the game's asset registry, where LoadAsset did not find it. The
-- registry's helper loads from a package and asset name, as UE4SS's BPModLoaderMod does. Read with gate1_read.lua.
local function valid(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local helpers = StaticFindObject('/Script/AssetRegistry.Default__AssetRegistryHelpers')
if not valid(helpers) then print('no asset registry helpers') return end
local ok, asset = pcall(function()
    return helpers:GetAsset({
        PackageName = FName('/Game/ImprovedMovement/Animations/GateTests1/A_IM_Gate_Test_Vault_Clip1'),
        AssetName = FName('A_IM_Gate_Test_Vault_Clip1'),
    })
end)
if not ok then print('GetAsset failed: ' .. tostring(asset))
elseif not valid(asset) then print('GetAsset found nothing')
else print('GetAsset gave ' .. asset:GetFullName()) end
