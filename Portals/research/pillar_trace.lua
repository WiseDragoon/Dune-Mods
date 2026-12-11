-- Portals research (DevBridge, READ ONLY): the first pillar's box shape, and horizontal line traces at 4 heights of the stack at
-- 127595.9, 57437.6 (floor 5162.8): what does a trace along the camera's kind of ray hit, and where.
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function num(x) return tonumber(tostring(x)) or tostring(x) end
local kismet = StaticFindObject('/Script/Engine.Default__KismetSystemLibrary')
local pawn = FindFirstOf('DunePlayerController')
if not (valid(kismet) and valid(pawn)) then return 'no kismet or controller' end
-- the box element
for _, a in ipairs(FindAllOf('BP_BasicTable_Placeable_C') or {}) do
    if valid(a) and try(function() return a.m_BuildingType.Name:ToString() end) == 'WC_PortalPillar' and try(function() return a.bHidden end) ~= true then
        local comp = try(function() return a.SM_Prop_Basic_Table_01 end)
        local mesh = valid(comp) and try(function() return comp.StaticMesh end)
        local body = valid(mesh) and try(function() return mesh.BodySetup end)
        local g = valid(body) and try(function() return body.AggGeom end)
        local e = g and try(function() return g.BoxElems[1] end)
        if e then
            print(string.format('box elem: center %s %s %s  size %s %s %s', tostring(num(try(function() return e.Center.X end))), tostring(num(try(function() return e.Center.Y end))),
                tostring(num(try(function() return e.Center.Z end))), tostring(num(try(function() return e.X end))), tostring(num(try(function() return e.Y end))), tostring(num(try(function() return e.Z end)))))
        end
        local b = try(function() return mesh:GetBounds() end)
        print('mesh bounds: ' .. tostring(try(function() return num(b.BoxExtent.X) .. ' ' .. num(b.BoxExtent.Y) .. ' ' .. num(b.BoxExtent.Z) end)) .. '  origin ' ..
            tostring(try(function() return num(b.Origin.X) .. ' ' .. num(b.Origin.Y) .. ' ' .. num(b.Origin.Z) end)))
        break
    end
end
local X, Y, FLOOR = 127595.9, 57437.6, 5162.8
local NO = { R = 0, G = 0, B = 0, A = 0 }
for _, chan in ipairs({ 0, 1 }) do
    for level = 0, 3 do
        local z = FLOOR + level * 384 + 190
        local hit = {}
        local struck = try(function() return kismet:LineTraceSingle(pawn, { X = X - 500, Y = Y + 3, Z = z }, { X = X + 100, Y = Y + 3, Z = z }, chan, false, {}, 0, hit, true, NO, NO, 0) end)
        local at = struck and try(function() return hit.ImpactPoint end)
        local actor = struck and try(function() return hit.HitObjectHandle.Actor:Get() end)
        local cls = valid(actor) and try(function() return actor:GetClass():GetFName():ToString() end)
        print(string.format('channel %d, pillar %d (z %.0f): %s hit %s at x %s', chan, level + 1, z, tostring(struck), tostring(cls), at and tostring(num(try(function() return at.X end))) or '-'))
    end
end
return 'done'
