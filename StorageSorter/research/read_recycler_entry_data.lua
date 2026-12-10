-- Research (DevBridge, READS ONLY, valid-guarded), 2026-12-10: what a Recycler list entry's data holds (m_ItemStaticData), field by field.
local function ok(o) if o == nil then return false end local s, v = pcall(function() return o:IsValid() end) return s and v == true end
local function fname(o) return o:GetFName():ToString() end
local entries = FindAllOf('W_RecyclerListEntry_C') or {}
local first
for _, e in ipairs(entries) do if ok(e) and ok(e.m_ItemData) then first = e break end end
if not first then return 'no valid entry (is the Recycler window open?)' end
local d = first.m_ItemData
local sd = d.m_ItemStaticData
print('entry', pcall(function() return first.m_NameText:GetText():ToString() end))
local structProp
d:GetClass():ForEachProperty(function(p) if fname(p) == 'm_ItemStaticData' then structProp = p end end)
local st = structProp and structProp:GetStruct()
print('struct', st and st:GetFullName())
local names = {}
if st then st:ForEachProperty(function(p) names[#names + 1] = { fname(p), fname(p:GetClass()) } end) end
for _, nc in ipairs(names) do
    local v = pcall(function() return sd[nc[1]] end) and sd[nc[1]]
    local txt = tostring(v)
    if type(v) == 'userdata' then
        local s2, m = pcall(function() return v.m_Id end)
        if s2 and m then txt = txt .. ' m_Id=' .. tostring(m) end
        local s3, t = pcall(function() return v:ToString() end)
        if s3 then txt = txt .. ' "' .. tostring(t) .. '"' end
    end
    print('  ' .. nc[1] .. ':' .. nc[2] .. ' = ' .. txt)
end
