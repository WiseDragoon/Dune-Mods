-- DragBuild research: dump every CDT_BuildingData row (name, foundation/pillar flags, group, tier, hold type, mesh). Read-only.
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
local dt = StaticFindObject('/Game/Dune/Systems/Building/Data/CDT_BuildingData.CDT_BuildingData')
local ksl = StaticFindObject('/Script/Engine.Default__KismetSystemLibrary')
if not valid(dt) then return 'no table' end
local n=0
dt:ForEachRow(function(name, row)
  n=n+1
  local mesh='?'; pcall(function() mesh = ksl:Conv_SoftObjectReferenceToString(row.m_StaticMesh):ToString():match('[^/]+$') or '?' end)
  local grp='?'; pcall(function() grp=row.m_BuildableGroupType.Name:ToString() end)
  local tier='?'; pcall(function() tier=row.m_BuildableTier.Name:ToString() end)
  local fac='?'; pcall(function() fac=row.m_BuildableFaction.Name:ToString() end)
  local hold='?'; pcall(function() hold=tostring(row.m_BuildAndFillHoldTime) end)
  local disp='?'; pcall(function() disp=row.m_DisplayName:ToString() end)
  print(string.format('%s|F=%s|P=%s|show=%s|grp=%s|tier=%s|fac=%s|hold=%s|mesh=%s|"%s"', tostring(name), tostring(row.m_bIsFoundation), tostring(row.m_bIsPillar), tostring(row.m_bShowInList), grp, tier, fac, hold, mesh, disp))
end)
return n
