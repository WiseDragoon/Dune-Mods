-- Portals research probe 46 (DevBridge, READ-ONLY): every component of each Carrier (class, collision, world location, distance from the actor's origin) so a part that sits far
-- from the body (the log's "its body" half-size went 2224 -> 3183 cm after a manual grab and release, 2026-12-12) can be named. Colliding parts are what GetActorBounds(true) measures.
--   tools/bridge.sh Portals/research/probe46_carrier_parts.lua
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function fname(o) return valid(o) and try(function() return o:GetFName():ToString() end) or '?' end
for _, v in ipairs(FindAllOf('DuneVehicle') or {}) do
    if valid(v) and fname(v):find('Transport', 1, true) and fname(v):sub(1, 9) ~= 'Default__' then
        local o = try(function() return v:K2_GetActorLocation() end)
        print(string.format('== %s at %.0f %.0f %.0f', fname(v), o.X, o.Y, o.Z))
        local rows = {}
        local cls, depth = try(function() return v:GetClass() end), 0
        while valid(cls) and depth < 12 do
            local owner = fname(cls)
            if owner == 'Actor' or owner == 'Object' then break end
            pcall(function() cls:ForEachProperty(function(prop)
                local pname = fname(prop)
                local full = try(function() return prop:GetFullName() end) or ''
                if full:match('^ObjectProperty') then
                    local p = try(function() return v[pname] end)
                    if valid(p) and try(function() return p:IsA(StaticFindObject('/Script/Engine.SceneComponent')) end) then
                        local l = try(function() return p:K2_GetComponentLocation() end)
                        local col = try(function() return p:GetCollisionEnabled() end)
                        if l and type(l.X) == 'number' then
                            local d = math.sqrt((l.X - o.X) ^ 2 + (l.Y - o.Y) ^ 2 + (l.Z - o.Z) ^ 2)
                            rows[#rows + 1] = { d = d, text = string.format('%-34s %-24s collision %s  at %7.0f %7.0f %6.0f  %6.0f cm from the origin', pname, fname(try(function() return p:GetClass() end)), tostring(col), l.X, l.Y, l.Z, d) }
                        end
                    end
                end
            end) end)
            cls = try(function() return cls:GetSuperStruct() end) depth = depth + 1
        end
        table.sort(rows, function(a, b) return a.d > b.d end)
        for _, r in ipairs(rows) do print(r.text) end
    end
end
return 'done'
