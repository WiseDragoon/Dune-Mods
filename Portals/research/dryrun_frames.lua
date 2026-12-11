-- Research (DevBridge), 2026-12-11: a READ-ONLY dry run of what Scripts/world.lua would see in the live world: the placed pillars and arcs, the
-- frames found among them, the consoles, which frame each would get, its front, the power match (a console's base against the totems) and
-- whether the opening of its frame is clear. Spawns nothing, writes nothing.   tools/bridge.sh Portals/research/dryrun_frames.lua
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/.claude/worktrees/festive-greider-f5dfd6/Portals'
local world = dofile(ROOT .. '/Scripts/world.lua')
local frame = dofile(ROOT .. '/Scripts/frame.lua')
local placed = dofile(ROOT .. '/Scripts/placed.lua')
local opening = dofile(ROOT .. '/Scripts/opening.lua')
local function s(f) local ok, v = pcall(f) if ok then return tostring(v) end return 'ERR ' .. tostring(v):sub(1, 60) end

local pillars, arcs = placed.list()
print(string.format('placed: %d pillars, %d arcs', #pillars, #arcs))
local zs = {}
for _, p in ipairs(pillars) do zs[#zs + 1] = string.format('(%.0f %.0f %.0f)', p.x, p.y, p.z) end
print('pillars: ' .. table.concat(zs, ' '))
zs = {}
for _, a in ipairs(arcs) do zs[#zs + 1] = string.format('(%.0f %.0f %.0f yaw %.1f)', a.x, a.y, a.z, a.yaw) end
print('arcs: ' .. table.concat(zs, ' '))
local frames = frame.find(pillars, arcs, world.CFG)
print('frames: ' .. #frames)
for i, f in ipairs(frames) do
    print(string.format('  frame %d: middle %.0f %.0f %.0f, %d tiles, %.0f cm high, line %.1f degrees', i, f.x, f.y, f.z, f.tiles, f.height, f.yaw))
end

local cons = {}
for _, a in ipairs(FindAllOf('BP_SpiceSiloContainer_C') or {}) do
    if a:IsValid() and s(function() return a.m_BuildingType.Name:ToString() end) == 'WC_PortalConsole' and s(function() return a.m_bIsHologram end) == 'false'
        and s(function() return a.m_TotemOwnerEntityId.m_Id end) ~= '0' then
        local l, r = a:K2_GetActorLocation(), a:K2_GetActorRotation()
        cons[#cons + 1] = { actor = a, x = l.X, y = l.Y, z = l.Z, yaw = r.Yaw }
    end
end
print('consoles: ' .. #cons)
local owner = frame.assign(frames, cons, world.CFG)
for i, c in ipairs(cons) do
    local totem = c.actor.m_TotemOwnerEntityId.m_Id
    local f = owner[i]
    local fx, fy = frame.facing(c.yaw)
    print(string.format('  console %d at %.0f %.0f %.0f yaw %.1f (points %.2f %.2f), base %s, on=%s, frame: %s', i, c.x, c.y, c.z, c.yaw, fx, fy, tostring(totem),
        s(function() return c.actor:IsPlaceableOn() end), f and string.format('middle %.0f %.0f, %d tiles', f.x, f.y, f.tiles) or 'none'))
    if f then
        local g = frame.gate(f, world.CFG, { x = fx, y = fy })
        local blocker = opening.blocker(c.actor, g, { c.actor })
        print(string.format('    gate: front %.1f degrees, half %.1f, height %.1f; opening blocker: %s', g.yaw, g.half, g.height, tostring(blocker)))
    end
end
local match = {}
for _, t in ipairs(FindAllOf('DunePlaceableTotem') or {}) do
    local id = s(function() return t.EntityId.m_Id end)
    local arr = t.m_PowerCircuits
    match[#match + 1] = string.format('%s: %d circuits, %s / %s', id, #arr, s(function() return arr[1].m_TotalPowerProduction end), s(function() return arr[1].m_TotalPowerConsumption end))
end
print('totems (id: circuits, production / consumption): ' .. table.concat(match, '; '))
