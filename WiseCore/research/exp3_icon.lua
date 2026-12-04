-- WiseCore experiment 3 (DevBridge, WiseCore 0.0.2): a run-time PNG as the WiseCore tab's icon. Run experiment 2
-- first (the tab row). One stage per run, each logged to UE4SS.log before its risky call (experiment 3's first try,
-- all in one chunk, crashed the game inside UE4SS: assigning a texture to a soft property from Lua):
--   S.stage = 'A'  import the PNG (KismetRenderingLibrary:ImportFileAsTexture2D)
--   S.stage = 'B'  root it (WC_Root), force a garbage collection, check it survived
--   S.stage = 'C'  check the soft-reference layout on a game row's icon, then point our tab's icon at the texture
--                  (WC_SetSoftObject) and read it back
-- Run as: tools/bridge.sh -e "S.stage='A'" && tools/bridge.sh WiseCore/research/exp3_icon.lua
local PNG = 'Z:/home/wisedragoon/Git/dune-mods/ATM/Icons/ATM.png'
local CATS = '/Game/Dune/Systems/Building/Data/DT_BuildableUiCategory.DT_BuildableUiCategory'
local PLACEABLES = '/Game/Dune/Systems/Building/Data/CDT_PlaceableData.CDT_PlaceableData'
local stage = S.stage or 'A'
local function step(text) log('[WC exp3 ' .. stage .. '] ' .. text) print(text) end
local function texture()
    local t = S.wcIcon and StaticFindObject(S.wcIcon)
    return valid(t) and t or nil
end

if stage == 'A' then
    local krl = StaticFindObject('/Script/Engine.Default__KismetRenderingLibrary')
    local ctx = FindFirstOf('PlayerController')
    step('context ' .. (valid(ctx) and full(ctx) or 'NONE'))
    if not valid(ctx) then return end
    step('importing ' .. PNG)
    local tex = krl:ImportFileAsTexture2D(ctx, PNG)
    step('imported: ' .. (valid(tex) and full(tex) or 'FAILED'))
    if valid(tex) then
        S.wcIcon = tex:GetFullName():match('^%S+ (.+)$') -- "Texture2D /Engine/Transient.Texture2D_N" -> the path
        step(string.format('size %dx%d, path %s', tex:Blueprint_GetSizeX(), tex:Blueprint_GetSizeY(), S.wcIcon))
    end
elseif stage == 'B' then
    local tex = texture()
    step('texture before: ' .. tostring(tex and full(tex)))
    if not tex then return end
    step('rooting')
    step('WC_Root: ' .. tostring(WC_Root(tex:GetAddress())))
    step('collecting garbage')
    StaticFindObject('/Script/Engine.Default__KismetSystemLibrary'):CollectGarbage()
    step('texture after GC: ' .. tostring(texture() and full(texture())))
elseif stage == 'C' then
    local tex = texture()
    if not tex then step('no texture (run A and B)') return end
    -- the layout, on the Small Storage Container's own icon (m_BuildableIcon @240): names at +16 and +24
    local p = StaticFindObject(PLACEABLES)
    local row = WC_FindRow(p:GetAddress(), FName('SpiceSilo_Placeable'):GetComparisonIndex(), 0)
    local raw = NativeRead(row + 240, 48)
    local function name(at) local i, n = string.unpack('<I4I4', raw, at) return NativeName(i, n) end
    step('game icon field: package ' .. tostring(name(17)) .. ', asset ' .. tostring(name(25)))
    -- our tab's icon field (m_FactionIcon, offset from reflection)
    local offset
    StaticFindObject('/Script/DuneSandbox.BuildableUiCategoryDataRow'):ForEachProperty(function(q)
        if q:GetFName():ToString() == 'm_FactionIcon' then offset = q:GetOffset_Internal() end
    end)
    local cats = StaticFindObject(CATS)
    local tab = WC_FindRow(cats:GetAddress(), FName('WiseCore'):GetComparisonIndex(), 0)
    step(string.format('tab row %s, m_FactionIcon @%s', tostring(tab), tostring(offset)))
    if not tab or not offset then return end
    step('setting the tab icon')
    local ok, why = WC_SetSoftObject(tab + offset, tex:GetAddress())
    step('WC_SetSoftObject: ' .. tostring(ok) .. ' ' .. tostring(why or ''))
    local ksl = StaticFindObject('/Script/Engine.Default__KismetSystemLibrary')
    step('tab icon now: ' .. ksl:Conv_SoftObjectReferenceToString(cats:FindRow('WiseCore').m_FactionIcon):ToString())
end
