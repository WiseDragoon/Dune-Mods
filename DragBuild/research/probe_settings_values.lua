-- DragBuild research: live values of the building settings and the player state (read-only).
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
local s = StaticFindObject('/Script/DuneSandbox.Default__BuildingSettings')
if not valid(s) then return 'no settings' end
for _,k in ipairs({'m_BuildingCellSize','m_BuildRange','m_DefaultBuildAndFillTimeInSeconds','m_BuildAndFillStartThresholdTimerInSeconds',
  'm_BuildingHeightLimitInM','m_bEnableStabilizationSystem','m_BuildableDetectionDistance','m_PlacementGhostRadius',
  'm_BuildingOverlapTraceChannel','m_PlacementGhostLineTraceChannel','m_PlacementGhostObjectType','s_BuildingBlueprintMaxPiecesPerFrame',
  'm_BuildingBlueprintMaxPlaceablesPerFrame','m_FreeRotateSpeed','m_FreeTranslateMax'}) do
  local ok,v=pcall(function() return s[k] end)
  print(k..' = '..tostring(ok and v))
end
local ok,n=pcall(function() local t={}; s.m_BuildableBuildAndFillHoldTimes:ForEach(function(k,v) t[#t+1]=tostring(k:get())..'->'..tostring(v:get()) end); return table.concat(t,', ') end)
print('m_BuildableBuildAndFillHoldTimes = '..tostring(ok and n or n))
local okh, hn = pcall(function() return s.m_BuildingHologramCollisionProfile:ToString() end)
print('m_BuildingHologramCollisionProfile = '..tostring(okh and hn))
local ok2, bc = pcall(function() local t={}; s.m_BuildingBrushVisibilityBlockingChannels:ForEach(function(i,v) t[#t+1]=tostring(v:get()) end); return table.concat(t,',') end)
print('m_BuildingBrushVisibilityBlockingChannels = '..tostring(ok2 and bc))
local pas = StaticFindObject('/Script/DuneSandbox.Default__PlayerActionSystemSettings')
if valid(pas) then print('PlayerActionSystemSettings.m_MaxActionsPerFrame = '..tostring(pas.m_MaxActionsPerFrame)) end
local pc = FindFirstOf('DunePlayerController')
print('DunePlayerController: '..(valid(pc) and full(pc) or 'none'))
if valid(pc) then local p=pc.Pawn; print('pawn: '..(valid(p) and full(p) or 'none')) end
