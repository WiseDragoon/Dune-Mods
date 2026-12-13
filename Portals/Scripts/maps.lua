-- What each map last published about its portals, for the portals of the OTHER maps: one text file (maps.txt in the mod's folder) with a section for each
-- map. A map writes its own section while the player is in it; the console of another map lists the portals of the sections it reads (the user,
-- 2026-12-12: in single player nobody can change a map the player is not in, so the last state saved is the real one). No UE4SS calls
-- (tests/maps_test.lua).
--
--   [Survival_1]
--   portal | place | name | x | y | z | gate x | gate y | gate z | front x | front y | half | height | front yaw | built | powered
--   arrival | arrival point name | x | y | z
--
-- A portal's place is its console's place in whole metres ("12 -34 5", network.lua N.idAt); a gate is frame.lua's (the floor point in the middle
-- of the opening, the way it faces, half its width, its height). An arrival point is where the game's own map travel puts the player (a
-- TravelDestinationComponent: "Overland_to_PolarCap_N1"). Everything in cm.
local M = {}

-- What the game calls its maps (the travel dialog said "Polar Sink" for the Polar Cap, 2026-12-12); an unknown map shows its own key.
M.LABELS = { Survival_1 = 'Hagga Basin', PolarCap_1 = 'Polar Sink', DeepDesert_1 = 'Deep Desert' }

-- The map a world name is: 'World /Game/Dune/Maps/Arrakis/SOC_1/Survival_1.Survival_1' -> 'Survival_1'. Nil for anything else.
function M.key(world)
    local tail = tostring(world or ''):match('([^/]+)$')
    local key = tail and tail:match('^([^%.%s]+)')
    if key and key ~= '' then return key end
end

function M.label(key) return M.LABELS[key] or key end

-- True when an arrival point stands in the world: the game's actors read 0, 0, 0 until they are placed (the Deep Desert's did when the player arrived, 2026-12-12:
-- all six points were published at 0, 0, 0 and the list was kept).
function M.placed(x, y, z) return not (x == 0 and y == 0 and z == 0) end

local function split(line)
    local fields = {}
    for field in (line .. '|'):gmatch('([^|]*)|') do fields[#fields + 1] = field:match('^%s*(.-)%s*$') end
    return fields
end

-- The sections of a file's text: { key = { portals = { ... }, arrivals = { ... } } }. A line that does not parse is skipped.
function M.parse(text)
    local maps, section = {}, nil
    for line in (text or ''):gmatch('[^\r\n]+') do
        local key = line:match('^%s*%[([^%]]+)%]%s*$')
        if key then
            section = maps[key] or { portals = {}, arrivals = {} }
            maps[key] = section
        elseif section and line:sub(1, 1) ~= '#' then
            local f = split(line)
            if f[1] == 'portal' and #f >= 16 then
                local n, ok = {}, true
                for i = 4, 14 do n[i] = tonumber(f[i]) if not n[i] then ok = false end end
                if ok and f[2] ~= '' then
                    section.portals[#section.portals + 1] = { id = f[2], name = f[3], x = n[4], y = n[5], z = n[6],
                        gate = { x = n[7], y = n[8], z = n[9], fx = n[10], fy = n[11], half = n[12], height = n[13], yaw = n[14] },
                        built = f[15] == '1', powered = f[16] == '1' }
                end
            elseif f[1] == 'arrival' and #f >= 5 and f[2] ~= '' and tonumber(f[3]) and tonumber(f[4]) and tonumber(f[5]) then
                section.arrivals[#section.arrivals + 1] = { name = f[2], x = tonumber(f[3]), y = tonumber(f[4]), z = tonumber(f[5]) }
            end
        end
    end
    return maps
end

-- The text of the sections, in a fixed order (so a map that changed nothing writes the same text).
function M.serialize(maps)
    local keys = {}
    for k in pairs(maps) do keys[#keys + 1] = k end
    table.sort(keys)
    local lines = { '# Portals: what each map last published (portals and arrival points, cm). Written by the mod; the portals of the other maps are listed from here.' }
    for _, k in ipairs(keys) do
        lines[#lines + 1] = '[' .. k .. ']'
        local portals = {}
        for _, p in ipairs(maps[k].portals) do portals[#portals + 1] = p end
        table.sort(portals, function(a, b) return a.id < b.id end)
        for _, p in ipairs(portals) do
            local g = p.gate
            lines[#lines + 1] = string.format('portal | %s | %s | %.0f | %.0f | %.0f | %.0f | %.0f | %.0f | %.5f | %.5f | %.0f | %.0f | %.2f | %d | %d', p.id,
                p.name or '', p.x, p.y, p.z, g.x, g.y, g.z, g.fx, g.fy, g.half, g.height, g.yaw, p.built and 1 or 0, p.powered and 1 or 0)
        end
        local arrivals = {}
        for _, a in ipairs(maps[k].arrivals) do arrivals[#arrivals + 1] = a end
        table.sort(arrivals, function(a, b)
            if a.name ~= b.name then return a.name < b.name end
            if a.x ~= b.x then return a.x < b.x end
            return a.y < b.y
        end)
        for _, a in ipairs(arrivals) do lines[#lines + 1] = string.format('arrival | %s | %.0f | %.0f | %.0f', a.name, a.x, a.y, a.z) end
    end
    return table.concat(lines, '\n') .. '\n'
end

-- The file's text with the section of `key` replaced by these portals ({ id, name, x, y, z, gate, built, powered } each) and, when given, these arrival
-- points ({ name, x, y, z } each; nil keeps the ones the file has). Returns the new text.
function M.publish(text, key, portals, arrivals)
    local maps = M.parse(text)
    local old = maps[key]
    maps[key] = { portals = portals, arrivals = arrivals or (old and old.arrivals) or {} }
    return M.serialize(maps)
end

-- The arrival points of a map the portals use: the list the mod last read in the map (the section of `maps`) when it has any, else the list the mod
-- ships for it (`shipped`, Scripts/arrival_points.lua: { key = { { name, x, y, z } ... } }), else none. The two are never mixed: a list read in game
-- replaces the shipped one whole.
function M.arrivalsOf(maps, key, shipped)
    local section = maps[key]
    if section and #section.arrivals > 0 then return section.arrivals end
    return shipped and shipped[key] or {}
end

-- The portals of the other maps, as network.lua lists them: { id ('Map:place'), place, name, map, label, remote = true, x, y, z, gate, built,
-- powered, fuel = 0, arrivals (the map's arrival points, M.arrivalsOf) }. `here` is the key of the map the player is in: its own section is not listed.
function M.remote(maps, here, shipped)
    local list = {}
    local keys = {}
    for k in pairs(maps) do if k ~= here then keys[#keys + 1] = k end end
    table.sort(keys)
    for _, k in ipairs(keys) do
        local arrivals = M.arrivalsOf(maps, k, shipped)
        for _, p in ipairs(maps[k].portals) do
            list[#list + 1] = { id = k .. ':' .. p.id, place = p.id, name = p.name, map = k, label = M.label(k), remote = true, x = p.x, y = p.y, z = p.z,
                gate = p.gate, built = p.built, powered = p.powered, fuel = 0, arrivals = arrivals }
        end
    end
    return list
end

-- The arrival point of a map nearest (on the ground plan) to the place (x, y), among the ones the game's travel from another map uses
-- ("Overland_to_..."): the dungeons' return points are not one. Nil when there is none.
function M.nearest(arrivals, x, y)
    local best, bestD
    for _, a in ipairs(arrivals or {}) do
        if a.name:sub(1, 12) == 'Overland_to_' then
            local d = (a.x - x) ^ 2 + (a.y - y) ^ 2
            if not bestD or d < bestD or (d == bestD and a.name < best.name) then best, bestD = a, d end
        end
    end
    return best
end

return M
