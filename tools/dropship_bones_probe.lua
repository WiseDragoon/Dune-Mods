-- Reads the Sardaukar dropship's skeleton in its OPEN (bind) pose from one of the game's own cinematic ships, for tools/dropship_bones.lua. Read only.
--   tools/bridge.sh tools/dropship_bones_probe.lua > bones.txt     (the game must be in a world that has a BP_Cinematic_use_only__Dropship_* actor)
-- One line per bone: BIND,<name>,<x>,<y>,<z>,<qx>,<qy>,<qz>,<qw>,<scale>, in the skeletal mesh's component space (the frame the kit's static meshes are in).
local function valid(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end return nil end
local function nameOf(o) if not valid(o) then return 'NONE' end local n = try(function() return o:GetFName() end) if n == nil then return '?' end return tostring(try(function() return n:ToString() end) or '?') end
local ref
for _, c in ipairs(FindAllOf('SkeletalMeshComponent') or {}) do
    if valid(c) then
        local a = try(function() return c.SkeletalMeshAsset end)
        if valid(a) and nameOf(a):find('^SK_SDS_') then
            local o = try(function() return c:GetOwner() end)
            if valid(o) and nameOf(o):find('^BP_Cinematic_use_only__Dropship') then ref = c break end
        end
    end
end
if not valid(ref) then print('no reference ship') return end
local n = try(function() return ref:GetNumBones() end) or 0
for i = 0, n - 1 do
    local name = try(function() return ref:GetBoneName(i):ToString() end)
    local t = name and try(function() return ref:GetSocketTransform(FName(name), 2) end)
    if t then print(string.format('BIND,%s,%.3f,%.3f,%.3f,%.6f,%.6f,%.6f,%.6f,%.3f', name, t.Translation.X, t.Translation.Y, t.Translation.Z, t.Rotation.X, t.Rotation.Y, t.Rotation.Z, t.Rotation.W, t.Scale3D.X)) end
end
