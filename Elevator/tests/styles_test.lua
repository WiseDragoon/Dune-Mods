-- Tests for Scripts/styles.lua: which railing goes with which floor tiles. Pure Lua 5.4, run from the repository root:
--   lua5.4 Elevator/tests/styles_test.lua
local here = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/[^/]+$') or '.'
local styles = dofile(here .. '/../Scripts/styles.lua')

local passed = 0
local function check(cond, what)
    if not cond then error('FAILED: ' .. what, 2) end
    passed = passed + 1
end

-- the railing names the user's matching uses (2026-12-21), by the ids styles.RAILS keeps them under
local NAMES = {
    ['choam-facility'] = 'CHOAM Facility Railing', ['choam-shelter'] = 'CHOAM Shelter Railing', ['harkonnen'] = 'Harkonnen Railing',
    ['atreides'] = 'Atreides Railing', ['duneman'] = 'Duneman Railing', ['smuggler'] = 'Smuggler Railing', ['sardaukar'] = 'Sardaukar Railing',
    ['observer'] = 'CHOAM Facility Observer Railing', ['watershipper'] = 'Water Shipper Railing',
}
-- the user's matching: every tile style and its railing
local MATCHING = {
    ['CHOAM Facility Rooftop'] = 'CHOAM Facility Railing', ['CHOAM Facility Triangle Rooftop'] = 'CHOAM Facility Railing',
    ['CHOAM Facility Floor'] = 'CHOAM Facility Railing', ['CHOAM Facility Triangle Floor'] = 'CHOAM Facility Railing',
    ['CHOAM Shelter Rooftop'] = 'CHOAM Shelter Railing', ['CHOAM Shelter Triangle Rooftop'] = 'CHOAM Shelter Railing',
    ['CHOAM Shelter Floor'] = 'CHOAM Shelter Railing', ['CHOAM Shelter Triangle Floor'] = 'CHOAM Shelter Railing',
    ['Harkonnen Rooftop'] = 'Harkonnen Railing', ['Harkonnen Triangle Rooftop'] = 'Harkonnen Railing',
    ['Harkonnen Floor'] = 'Harkonnen Railing', ['Harkonnen Triangle Floor'] = 'Harkonnen Railing',
    ['Atreides Rooftop'] = 'Atreides Railing', ['Atreides Triangle Rooftop'] = 'Atreides Railing',
    ['Atreides Floor'] = 'Atreides Railing', ['Atreides Triangle Floor'] = 'Atreides Railing',
    ['Duneman Floor'] = 'Duneman Railing', ['Duneman Triangle Floor'] = 'Duneman Railing',
    ['Smuggler Floor'] = 'Smuggler Railing', ['Smuggler Triangle Floor'] = 'Smuggler Railing', ['Smuggler Triangle Rooftop'] = 'Smuggler Railing',
    ['Sardaukar Rooftop'] = 'Sardaukar Railing', ['Sardaukar Triangle Rooftop'] = 'Sardaukar Railing',
    ['Sardaukar Floor'] = 'Sardaukar Railing', ['Sardaukar Floor 2'] = 'Sardaukar Railing', ['Sardaukar Triangle Floor'] = 'Sardaukar Railing',
    ['Observer Floor'] = 'CHOAM Facility Observer Railing',
    ['Caladan Palace Ceiling'] = 'Atreides Railing',
    ['Water Shipper Floor'] = 'Water Shipper Railing', ['Water Shipper Floor 2'] = 'Water Shipper Railing',
}

-- how far each railing's mesh reaches from its pivot (cm, bounds read in game 2026-12-21): y toward its outside face, z up
local REACH = {
    ['choam-facility'] = { y = 29.3, z = 116.3 }, ['choam-shelter'] = { y = 29.4, z = 133.6 }, ['harkonnen'] = { y = 35.8, z = 112.0 },
    ['atreides'] = { y = 31.3, z = 111.9 }, ['duneman'] = { y = 83.9, z = 123.2 }, ['smuggler'] = { y = 60.9, z = 120.1 },
    ['sardaukar'] = { y = 46.2, z = 113.3 }, ['watershipper'] = { y = 52.7, z = 113.4 }, ['observer'] = { y = 56.6, z = 113.5 },
}
for id in pairs(styles.RAILS) do
    local r = styles.RAIL_REACH[id]
    check(REACH[id] and r and r.y == REACH[id].y and r.z == REACH[id].z, id .. ': its reach is the mesh bounds read in game')
end
for id in pairs(styles.RAIL_REACH) do check(styles.RAILS[id], id .. ': a reach only for a railing that exists') end

local seen, total = {}, 0
for _, list in ipairs({ styles.LIST, styles.TRIANGLES }) do
    for _, style in ipairs(list) do
        total = total + 1
        seen[style.label] = true
        check(NAMES[style.rail] == MATCHING[style.label], style.label .. ': ' .. tostring(NAMES[style.rail]) .. ' (the matching says ' .. tostring(MATCHING[style.label]) .. ')')
        check(styles.railMesh(style) == styles.RAILS[style.rail] and styles.railMesh(style):find('Railing'), style.label .. ' has a railing mesh')
        check(styles.railReach(style) == styles.RAIL_REACH[style.rail] and REACH[style.rail].y == styles.railReach(style).y, style.label .. ' has its railing\'s reach')
    end
end
local listed = 0
for label in pairs(MATCHING) do
    listed = listed + 1
    check(seen[label], 'the matching names a style that exists: ' .. label)
end
check(total == listed and total == 30, 'every one of the 30 styles is in the matching')

-- a mixed car's tiles: each tile's own style gives its railing, and a pair has one railing for both
for _, square in ipairs(styles.MIXED) do
    local tri = styles.tile(square, 'mixed', true)
    check(square.rail == tri.rail, square.label .. ' and ' .. tri.label .. ' have the same railing')
end

-- the meshes: each loads from a path ending in its name, and the set of names is the railings'
for _, list in ipairs({ styles.LIST, styles.TRIANGLES }) do
    local seen = {}
    for _, style in ipairs(list) do
        local name = style.icon:match('^/Game/[%w_/]+/([%w_]+)%.%1$')
        check(name and not seen[name], style.label .. ' has a picture of its own, "<package>/<Name>.<Name>"')
        seen[name or ''] = true
    end
end
local names = styles.railNames()
local count = 0
for id, mesh in pairs(styles.RAILS) do
    count = count + 1
    check(mesh:match('^/Game/') and mesh:match('/([^/.]+)%.([^/.]+)$') and select(1, mesh:match('/([^/.]+)%.([^/.]+)$')) == select(2, mesh:match('/([^/.]+)%.([^/.]+)$')),
        id .. ': a mesh path "<package>/<Name>.<Name>"')
    check(names[mesh:match('%.([^.]+)$')], id .. "'s mesh name is in railNames")
end
check(count == 9 and next(names) ~= nil, 'nine railings')
local tiles = styles.meshNames()
for name in pairs(names) do check(not tiles[name], name .. ' is not also a floor tile name (the world\'s left-over tiles and railings are told apart)') end

return passed .. ' checks passed'
