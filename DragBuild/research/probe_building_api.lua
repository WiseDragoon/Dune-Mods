-- DragBuild research (2026-12-02, build 26983797): read-only reflection dump of the building action API.
-- Run with: tools/bridge.sh DragBuild/research/probe_building_api.lua   (no writes, no hooks)
local own, ptype = (function()
-- Safe reflection helpers (kind checked before any typed getter).
local function kindOf(p) local ok,k=pcall(function() return p:GetClass():GetFName():ToString() end); return ok and k or '?' end
local function ptype(p)
  local k=kindOf(p)
  if k=='ObjectProperty' or k=='WeakObjectProperty' or k=='SoftObjectProperty' or k=='ClassProperty' or k=='SoftClassProperty' or k=='LazyObjectProperty' then
    local ok,c=pcall(function() return p:GetPropertyClass():GetFName():ToString() end); if ok then k=k..'<'..c..'>' end
  elseif k=='StructProperty' then
    local ok,s=pcall(function() return p:GetStruct():GetFName():ToString() end); if ok then k=k..'<'..s..'>' end
  elseif k=='ArrayProperty' or k=='SetProperty' then
    local ok,i=pcall(function() return p:GetInner() end); if ok and i then k=k..'<'..ptype(i)..'>' end
  elseif k=='EnumProperty' or k=='ByteProperty' then
    local ok,e=pcall(function() local en=p:GetEnum(); if en and en:IsValid() then return en:GetFName():ToString() end end); if ok and e then k=k..'<'..e..'>' end
  end
  return k
end
local function own(path, wantProps, wantFuncs)
  local c=StaticFindObject(path)
  if not valid(c) then print('!! missing '..path); return end
  local sup='?'; pcall(function() local s=c:GetSuperStruct(); if valid(s) then sup=fname(s) end end)
  print('== '..path..'  : '..sup)
  if wantFuncs then
    c:ForEachFunction(function(f)
      local ps={}
      pcall(function() f:ForEachProperty(function(p) ps[#ps+1]=ptype(p)..' '..fname(p) end) end)
      local okf,fl=pcall(function() return f:GetFunctionFlags() end)
      print(string.format('  F %s(%s) 0x%x', fname(f), table.concat(ps,', '), okf and fl or 0))
    end)
  end
  if wantProps then
    c:ForEachProperty(function(p)
      local ok,off=pcall(function() return p:GetOffset_Internal() end)
      print(string.format('  P %-50s %s @%s', fname(p), ptype(p), ok and off or '?'))
    end)
  end
end
return own, ptype
end)()
for _,p in ipairs({
 '/Script/DuneSandbox.BuildingSystemAction',
 '/Script/DuneSandbox.BuildingSystemActionPlaceBuildable',
 '/Script/DuneSandbox.BuildingSystemActionFillHologram',
 '/Script/DuneSandbox.BuildingSystemActionSpawnBuildable',
 '/Script/DuneSandbox.BuildingSystemActionSpawnBuildableResponse',
 '/Script/DuneSandbox.BuildingSystemActionReplace',
 '/Script/DuneSandbox.BuildingBlueprintAction',
 '/Script/DuneSandbox.BuildingBlueprintActionPlace',
}) do own(p, true, true) end
for _,p in ipairs({
 '/Script/DuneSandbox.PlayerActionSystemSubsystem',
 '/Script/DuneSandbox.PlayerActionSystemHandler',
 '/Script/DuneSandbox.PlayerActionSystemMessage',
 '/Script/DuneSandbox.PlayerActionSystemSettings',
 '/Script/DuneSandboxCore.StringEnumValue',
}) do own(p, true, true) end
for _,p in ipairs({
 '/Script/DuneSandbox.BuildingSystemBrushHandler',
 '/Script/DuneSandbox.BuildableBrush',
 '/Script/DuneSandbox.BuildingBrush',
 '/Script/DuneSandbox.BuildingSystemGhostsHandler',
 '/Script/DuneSandbox.BuildingSystemAvailableResourcesHandler',
}) do own(p, true, true) end
own('/Script/DuneSandbox.BuildingPlayerCharacterComponent', true, true)
