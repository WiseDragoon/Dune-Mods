-- WiseCore research step 5 (CORE-PLAN.md): unlockable sets and build-menu tables, their row structs and sample rows.
local function walk(path)
    local s = StaticFindObject(path)
    while valid(s) do
        print('== ' .. full(s))
        s:ForEachProperty(function(p)
            local kind = p:GetClass():GetFName():ToString()
            local extra = ''
            if kind == 'ArrayProperty' or kind == 'SetProperty' then
                local inner = (kind == 'ArrayProperty') and p:GetInner() or nil
                if inner then extra = ' of ' .. inner:GetClass():GetFName():ToString()
                    if inner:GetClass():GetFName():ToString() == 'StructProperty' then extra = extra .. ' ' .. inner:GetStruct():GetFName():ToString() end end
            elseif kind == 'StructProperty' then extra = ' ' .. p:GetStruct():GetFName():ToString() end
            print(string.format('  %-40s %s%s @%d', p:GetFName():ToString(), kind, extra, p:GetOffset_Internal()))
        end)
        local ok, sup = pcall(function() return s:GetSuperStruct() end)
        s = ok and sup or nil
    end
end
walk('/Script/DuneSandbox.BuildableUnlockableSetsDataRow')
walk('/Script/DuneSandbox.BuildableUiSubcategoryDataRow')
walk('/Script/DuneSandbox.BuildableUiCategoryDataRow')
