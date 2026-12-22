#!/usr/bin/env python3
"""Storage Sorter's vehicle service, live: burn a parked ornithopter's fuel in the air, get off, and see the mod refuel
(and repair) it from the base.

  vehicle_test.py [VEHICLE_CLASS]        default BP_LightOrnithopter_Choam_C (the Scout)

The ornithopter must be parked in a base that has a Storage Sorter and a Vehicle Service Crane, with fuel cells in its
storages, and the character must be on foot. The script takes the driver seat, puts the ornithopter at 900 m altitude
until the gauge reads 97 % or less (in the air it burns fuel very fast) and back on its spot. The game itself runs the flight, so the
ornithopter comes home even if this script stops. The character is put back.
"""
import re, sys, time

sys.dont_write_bytecode = True
import game

ALT = 90000     # cm: the altitude it burns fuel at
SECONDS = 2     # the longest it stays up: a Scout that stays the full 2 s runs dry
TARGET = 0.97   # the fuel gauge that brings it home; fuel still burns on the way, so it lands lower

cls = sys.argv[1] if len(sys.argv) > 1 else 'BP_LightOrnithopter_Choam_C'
# the mods' own code: the Sorter's readers (tools/sorter_modules.lua) and Portals' way of moving a vehicle someone sits in
MODS = f"""local req = assert(loadfile('{game.GAME_ROOT}tools/sorter_modules.lua'))('{game.GAME_ROOT}')
local N, G = req('native'), req('game')
if not G.init(N) then print('ERROR: game.lua did not start') return end
local V = assert(loadfile('{game.GAME_ROOT}Portals/Scripts/vehicle.lua'))()
"""
VEHICLE = f"""local v
for _, p in ipairs(FindAllOf('DuneVehicle') or {{}}) do if valid(p) and fname(p:GetClass()) == '{cls}' then v = p break end end
if not v then print('ERROR: no {cls} here') return end
"""
FUEL = MODS + f"""local pc, pawn = G.player()
for _, c in ipairs(FindAllOf('DunePlayerCharacter') or {{}}) do if valid(c) and not fname(c):find('Default__') then pawn = c end end
local function cells(inv)
    local sum = 0
    for _, it in ipairs(inv and G.items(pawn, inv) or {{}}) do
        if it.template:find('^FuelCanister') then sum = sum + (G.cellAmount(pawn, it.id) or 0) end
    end
    return sum
end
local base = 0
for _, b in ipairs(G.everyStorage(pawn)) do base = base + cells(b.inv) end
print(string.format('FUEL %.1f %.1f %s', base, cells(G.backpack(pawn)), req('vehicles').label('{cls}')))
"""
# up, burn, home: a loop in the game, its progress in S.flight. Home means: take the falling speed away while still
# high, move, take away what is left.
FLIGHT = MODS + f"""local pc, v = me()
if not (valid(v) and V.is(v)) then print('ERROR: not in a vehicle') return end
if S.flight and S.flight.running then print('ERROR: a flight is still running') return end
local view = V.view(v)
local l, r = v:K2_GetActorLocation(), v:K2_GetActorRotation()
local home, rot = {{ X = l.X, Y = l.Y, Z = l.Z }}, {{ Pitch = r.Pitch, Yaw = r.Yaw, Roll = r.Roll }}
local function gauge()
    local ok, _, fraction = pcall(G.seatedFuel)
    return ok and fraction or -1
end
local f = {{ running = true, home = home, from = gauge(), lifted = 0 }}
S.flight = f
if not V.carry(v, {{ X = home.X, Y = home.Y, Z = {ALT} }}, rot) then f.running = false print('ERROR: the lift was refused') return end
local function stop()
    local s = V.velocity(v)
    if s then V.push(v, {{ x = -s.x, y = -s.y, z = -s.z }}) end
end
local step, ticks, handle = 'up', 0, nil
handle = LoopInGameThreadWithDelay(200, function()
    local ok, why = pcall(function()
        if not valid(v) then f.running, f.error = false, 'the vehicle is gone' CancelDelayedAction(handle) return end
        ticks = ticks + 1
        if step == 'up' then
            local z = v:K2_GetActorLocation().Z
            f.fuel, f.z = gauge(), z
            if (f.fuel >= 0 and f.fuel <= {TARGET}) or ticks >= {SECONDS} * 5 then
                f.aloft = ticks / 5
                stop()
                step = 'home'
            end
        elseif step == 'home' then
            if V.carry(v, {{ X = home.X, Y = home.Y, Z = home.Z + f.lifted }}, rot) then
                stop()
                if view then V.setView(v, view) end
                step = 'rest'
            else
                f.lifted = f.lifted + V.LIFT -- the exact spot was refused: a little higher at the next tick
            end
        else
            stop()
            f.fuel = gauge()
            f.running = false
            CancelDelayedAction(handle)
        end
    end)
    if not ok then f.error, step = tostring(why), 'home' end
end)
print('LIFTED')
"""


# each part's share of durability left, read the way the mod reads it
WEAR = MODS + VEHICLE + """local modules = G.vehicleModules(v:GetFullName():match('%s(.+)$'))
if not modules then print('ERROR: the parts cannot be read') return end
local worn, lowest = 0, 1
for _, m in ipairs(modules) do
    lowest = math.min(lowest, m.rel)
    if m.rel < 0.9999 then worn = worn + 1 end
end
print(string.format('WEAR %d of %d parts worn, the lowest at %.2f %%', worn, #modules, lowest * 100))
"""


def wear(when):
    found = re.search(r'WEAR ((\d+) .+)', game.lua(WEAR))
    print(f'{when}: {found[1]}')
    return int(found[2])


def fuel():
    out = game.lua(FUEL)
    found = re.search(r'FUEL (\S+) (\S+) (.+)', out)
    if not found:
        raise SystemExit(out)
    return float(found[1]), float(found[2]), found[3].strip()


x0, y0, z0, yaw0, pitch0, pawn = game.position()
if pawn != 'BP_DunePlayerCharacter_C':
    raise SystemExit('get off the vehicle first: the test starts on foot')
game.lua(MODS + VEHICLE + "if not V.view(v) then print('ERROR: not a flying vehicle') end")
base_before, bag_before, name = fuel()
print(f'fuel cells: {base_before:.1f} in the storages, {bag_before:.1f} in your backpack')
wear('before the flight')

for distance, side in ((d, s) for d in (220, 350, 500) for s in (90, 270, 0)):
    game.lua(VEHICLE + f'print(stand(v, {distance}, {side}, 40))')
    for _ in range(3):
        game.lua(VEHICLE + 'aim(v, 40)')
        time.sleep(0.7)
    time.sleep(1)
    out = game.lua(VEHICLE + "local i = lines(v).BP_EnterDriverSeatInteraction_C if valid(i) then i:OnCompleteInteraction() print('SEATED') end")
    if 'SEATED' in out:
        break
else:
    game.move(x0, y0, z0, yaw0, pitch0)
    raise SystemExit(f'FAIL: no driver prompt on the {name}')
time.sleep(4)

game.lua(FLIGHT)
for _ in range(20):
    time.sleep(1)
    out = game.lua("local f = S.flight print(string.format('FLIGHT %s gauge %.4f to %.4f, %.1f s up at %.0f m, raised %.0f cm on the way back %s',"
                   " tostring(f.running), f.from, f.fuel or -1, f.aloft or 0, (f.z or 0) / 100, f.lifted, f.error or ''))")
    if 'FLIGHT false' in out:
        break
else:
    raise SystemExit(f'FAIL: the {name} is not back; look at the game')
print(out)
time.sleep(3)
out = game.lua("local f, _, v = S.flight, me() local l, s = v:K2_GetActorLocation(), v:GetVelocity()"
               " print(string.format('HOME %.0f %.0f', math.sqrt((l.X - f.home.X) ^ 2 + (l.Y - f.home.Y) ^ 2 + (l.Z - f.home.Z) ^ 2),"
               " math.sqrt(s.X ^ 2 + s.Y ^ 2 + s.Z ^ 2)))")
off, speed = (float(n) for n in re.search(r'HOME (\S+) (\S+)', out).groups())
print(f'{off:.0f} cm from its spot, moving at {speed:.0f} cm/s')
if off > 100 or speed > 50:
    raise SystemExit(f'FAIL: the {name} is not at rest on its spot; the character is still in it')
wear('after the flight')

start = game.mark()
# the game gets off only after its exit-spot check is switched on, and the two need to be separate chunks
game.lua('local pc = me() pc:ServerToggleVehicleSeatExitLocationCheck(true, false)')
time.sleep(2)
game.lua('local pc = me() pc:ServerExitVehicleSeat()')
time.sleep(4)
if game.position()[5] != 'BP_DunePlayerCharacter_C':
    raise SystemExit('FAIL: still on the vehicle; get off by hand')

mine = rf'\[StorageSorter\] {re.escape(name)}: '
refuelled = game.wait_for(start, mine + 'refuelled', 90)
time.sleep(3)
print('\n'.join(game.since(start, mine)))
base_after, bag_after, _ = fuel()
print(f'fuel cells: {base_after:.1f} in the storages, {bag_after:.1f} in your backpack')
still_worn = wear('after the service')
game.move(x0, y0, z0, yaw0, pitch0)
if refuelled and base_after < base_before and bag_after == bag_before and not still_worn:
    print(f'PASS: repaired and refuelled from the storages ({base_before - base_after:.1f} fuel), your own cells untouched')
else:
    raise SystemExit('FAIL: see the lines above (is the vehicle in a base with a Sorter and a crane?)')
