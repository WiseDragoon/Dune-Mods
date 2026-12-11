-- Tests for Scripts/network.lua. Pure Lua 5.4: lua5.4 Portals/tests/network_test.lua
local here = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/[^/]+$') or '.'
local net = dofile(here .. '/../Scripts/network.lua')

local passed = 0
local function check(cond, what)
    if not cond then error('FAILED: ' .. what, 2) end
    passed = passed + 1
end

-- kinds and trip prices
check(net.kind('BP_Sandbike_CHOAM_C') == 'bike' and net.kind('BP_TreadWheel_C') == 'treadwheel', 'bike and treadwheel')
check(net.kind('BP_Buggy_CHOAM_C') == 'buggy' and net.kind('BP_SandCrawler_CHOAM_C') == 'sandcrawler', 'buggy and sandcrawler')
check(net.kind('BP_LightOrnithopter_Choam_C') == 'scout' and net.kind('BP_MediumOrnithopter_CHOAM_C') == 'assault', 'scout and assault')
check(net.kind('BP_TransportOrnithopter_CHOAM_C') == 'carrier', 'carrier')
check(net.kind('BP_ContainerVehicle_C') == 'container' and net.kind('BP_WaterContainerVehicle_C') == 'container', 'both containers')
check(net.kind({ 'BP_Sandbike_Mk3_C', 'BP_SandbikeBase_C', 'DuneSandbikeVehicle' }) == 'bike', 'a variant is found through its parents')
check(net.kind('BP_HunterSeeker_C') == nil, 'a drone has no kind')
check(net.trip('player') == 10 and net.trip('sandcrawler') == 35 and net.trip('scout') == 20, 'single prices')
check(net.trip('carrier') == 50, 'an empty carrier')
check(net.trip('carrier', { 'container' }) == 90, 'a carrier with a container: 50 + 40')
check(net.trip('carrier', { 'bike' }) == 65 and net.trip('carrier', { 'sandcrawler', 'container' }) == 125, 'a carrier adds what it carries')
check(net.trip('drone') == nil and net.trip('carrier', { 'drone' }) == nil, 'an unpriced kind has no trip')

local function portal(id, o)
    o = o or {}
    return { id = id, name = o.name or '', map = o.map or 'Survival_1', powered = o.powered ~= false, built = o.built ~= false,
        fuel = o.fuel or 0, chosen = o.chosen }
end

check(net.idAt(1234, -5678, 90) == '12 -57 1', 'an id is the place in whole metres')
check(net.title(portal('1 2 3')) == '1 2 3' and net.title(portal('1 2 3', { name = 'Home' })) == 'Home', 'a name, else the place')

local a, b, c = portal('1 0 0', { name = 'Base' }), portal('2 0 0', { name = 'Arrakeen' }), portal('3 0 0', { name = 'Cave' })
local far = portal('9 9 9', { map = 'DeepDesert_1' })
local ghost = portal('4 0 0', { name = 'Zulu', built = false })
local all = { a, b, c, far, ghost }

local d = net.destinations(all, a)
check(#d == 2 and d[1] == b and d[2] == c, 'the others on the same map, by name; a broken frame and other maps are left out')
check(net.destination(all, a) == b, 'no pick: the first by name')
a.chosen = c.id
check(net.destination(all, a) == c, 'the picked one')
check(net.pick(all, a, 1) == b.id, 'next wraps round to the first')
check(net.pick(all, a, -1) == b.id, 'previous from the last goes back one')
a.chosen = nil
check(net.pick(all, a, 1) == c.id and net.pick(all, a, -1) == c.id, 'with no pick the console shows the first (b): next is the one after it, previous wraps to the last')
a.fuel = 25 -- fuel is not the reason for any of the red shields below
a.chosen = 'gone'
do
    local to, state = net.destination(all, a)
    check(to == nil and state == 'gone', 'a pick that no longer exists goes nowhere (it does not fall back to another portal)')
end
check(net.pick(all, a, 1) == b.id and net.pick(all, a, -1) == c.id, 'E and F start from the end of the list they move toward')
check(net.shield(all, a, 10) == 'red', 'and the shield is red')
a.chosen = ghost.id
do
    local to, state = net.destination(all, a)
    check(to == ghost and state == 'down', 'a pick whose frame is down is still its destination, marked down (the user: turn red, not switch)')
    check(net.shield(all, a, 10) == 'red' and net.shield(all, a, 0) == 'red', 'the shield is red, whatever the fuel')
    check(net.pick(all, a, 1) == b.id and net.pick(all, a, -1) == c.id, 'E and F still step to the ones that stand')
end
ghost.built = true
check(net.shield(all, a, 10) == 'green', 'the frame stands again: green again, same destination')
ghost.built = false
a.chosen = c.id
c.built = false
check(net.destination(all, a) == c and select(2, net.destination(all, a)) == 'down' and net.shield(all, a, 10) == 'red', 'the picked portal is blocked: red, not b')
c.built = true
a.chosen = nil
do
    local blocked = portal('0 5 0', { name = 'Aaa', built = false })
    local with = { a, b, c, blocked }
    local to, state = net.destination(with, a)
    check(to == blocked and state == 'down' and net.shield(with, a, 10) == 'red', 'nothing picked: the first by name even when its frame is down, red; no silent move to the next')
    check(net.pick(with, a, 1) == b.id and net.pick(with, a, -1) == c.id, 'E and F from there')
    check(net.destination(with, blocked) == b, 'a console without a frame still has a destination for when its frame stands')
end
check(net.pick({ a }, a, 1) == nil and net.destination({ a }, a) == nil, 'alone: nowhere to go')

-- the shield
a.fuel = 25
check(net.shield(all, a, 10) == 'green', 'built, powered, a powered destination and fuel: green')
check(net.shield(all, a, 30) == 'red', 'too little fuel: red')
b.fuel = 10
check(net.shield(all, a, 30) == 'green', 'the network holds 35: another console fuels the whole network')
b.powered = false
check(net.shield(all, a, 10) == 'red', 'the destination has no power: red')
b.powered = true
a.powered = false
check(net.shield(all, a, 10) == 'off', 'no power here: off')
a.powered = true
a.built = false
check(net.shield(all, a, 10) == 'off', 'no frame: off')
a.built = true
check(net.shield({ a }, a, 10) == 'red', 'no destination: red')

do -- the reasons of a red shield
    a.fuel, b.fuel = 25, 0
    local colour, why = net.status(all, a, 10)
    check(colour == 'green' and why == nil, 'status: green has no reason')
    colour, why = net.status(all, a, 30)
    check(colour == 'red' and why == 'fuel', 'status: too little fuel')
    b.powered = false
    colour, why = net.status(all, a, 10)
    check(colour == 'red' and why == 'nopower', 'status: the other end has no power')
    b.powered = true
    a.chosen = ghost.id
    colour, why = net.status(all, a, 10)
    check(colour == 'red' and why == 'down', 'status: the destination is shut')
    a.chosen = 'gone'
    colour, why = net.status(all, a, 10)
    check(colour == 'red' and why == 'gone', 'status: the destination is not there')
    a.chosen = nil
    colour, why = net.status({ a }, a, 10)
    check(colour == 'red' and why == 'none', 'status: no other portal')
    a.powered = false
    check(net.status(all, a, 10) == 'off', 'status: off')
    a.powered = true
end

do -- what a red shield says to someone who walks into it
    a.fuel, b.fuel = 4, 0
    check(net.refusal(all, a, 10) == 'Base: not enough Spice Residue (10 needed, 4 in the network)', 'refusal: the fuel')
    a.fuelWhy = 'the helper is missing'
    check(net.refusal(all, a, 10) == 'Base: the fuel cannot be read (the helper is missing)', 'refusal: the fuel cannot be read')
    a.fuelWhy = nil
    a.fuel = 25
    check(net.refusal(all, a, 10) == nil, 'refusal: nothing to say when the shield is green')
    b.powered = false
    check(net.refusal(all, a, 10) == 'Base: Arrakeen has no power', 'refusal: the other end has no power')
    b.powered = true
    a.chosen = ghost.id
    check(net.refusal(all, a, 10) == 'Base: Zulu is not working', 'refusal: the destination is shut')
    a.chosen = 'gone'
    check(net.refusal(all, a, 10) == 'Base: the portal it goes to (gone) is not found', 'refusal: the destination is not there')
    a.chosen = nil
    check(net.refusal({ a }, a, 10) == 'Base: there is no other portal to go to', 'refusal: alone')
    a.powered = false
    check(net.refusal(all, a, 10) == nil, 'refusal: an off shield says nothing')
    a.powered = true
end

-- fuel on another map or in an unloaded console is out of reach
a.fuel, b.fuel, far.fuel = 0, 0, 500
check(net.shield(all, a, 10) == 'red', 'fuel only on another map: red')
check(net.charge(all, a, 10) == nil, '... and nothing to take')
far.fuel = 0
b.fuel, b.reachable = 50, false
check(net.shield(all, a, 10) == 'red' and net.charge(all, a, 10) == nil, 'fuel in a console that is not loaded is out of reach too')
b.reachable = nil

-- charging
a.fuel, b.fuel, c.fuel = 6, 20, 5
local take = net.charge(all, a, 10)
check(#take == 2 and take[1].portal == a and take[1].amount == 6 and take[2].portal == b and take[2].amount == 4,
    'the console you stand at first, then the others by name')
take = net.charge(all, c, 50)
check(take == nil, 'the network does not hold 50')
take = net.charge(all, c, 31)
check(take and #take == 3 and take[1].portal == c and take[1].amount == 5 and take[2].portal == b and take[2].amount == 20 and take[3].portal == a and take[3].amount == 6, 'it takes from every console that has some, the others by id')
a.fuel, b.fuel, c.fuel = 0, 0, 0
check(#net.charge(all, a, 0) == 0, 'a free trip takes nothing')
do -- the others are taken by name, not by place: a console with a name that sorts first but a later place goes first
    local x, y, z = portal('9 0 0', { name = 'Aardvark', fuel = 5 }), portal('1 0 0', { name = 'Zebra', fuel = 5 }), portal('5 0 0', { name = 'Mid', fuel = 0 })
    local list = { x, y, z }
    local t = net.charge(list, z, 8)
    check(#t == 2 and t[1].portal == x and t[1].amount == 5 and t[2].portal == y and t[2].amount == 3, 'after the departure console: Aardvark (place 9) before Zebra (place 1)')
end

-- destinations.txt: saved, read back, and followed when a console is moved
local saved = net.serialize({ ['12 -34 5'] = '20 11 5', ['20 11 5'] = '12 -34 5', ['3 3 3'] = '' })
local back = net.parse(saved)
check(back['12 -34 5'] == '20 11 5' and back['20 11 5'] == '12 -34 5' and back['3 3 3'] == nil and (function() local n = 0 for _ in pairs(back) do n = n + 1 end return n end)() == 2,
    'the picks are written one per line and read back (an empty pick is not written)')
check(next(net.parse(nil)) == nil and next(net.parse('# just a note\n\njunk without a bar\n | \n')) == nil, 'a missing file, notes and junk read as nothing')
local ch = { ['12 -34 5'] = '20 11 5', ['20 11 5'] = '12 -34 5', ['7 7 7'] = '12 -34 5' }
check(net.follow(ch, '12 -34 5', '13 -34 5') and ch['13 -34 5'] == '20 11 5' and ch['12 -34 5'] == nil and ch['20 11 5'] == '13 -34 5' and ch['7 7 7'] == '13 -34 5',
    'a moved console keeps its pick, and the picks that pointed at it follow it')
check(net.follow(ch, '99 99 99', '98 98 98') == false and net.follow(ch, '13 -34 5', '13 -34 5') == false, 'a console with no pick and nobody pointing at it: nothing changes')

print(string.format('Portals network tests: %d checks passed', passed))
return passed
