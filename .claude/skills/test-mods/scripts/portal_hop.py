#!/usr/bin/env python3
"""Sends the character through a portal of the Portals mod and reports what the mod did.

  portal_hop.py MAP PORTAL [--across CM] [--confirm]

MAP and PORTAL name a line of the mod's maps.txt (e.g. Survival_1 "Landing Pads"); the character must be on that map,
on foot. The character is put in front of the gate, then behind it, which the mod sees as a walk through.

- Portal to the same map: the mod moves the character at once; the script prints the trip and then puts it back.
- Portal to another map: the game asks "Travel Confirmation". Without --confirm the script closes the dialog (nothing is
  spent) and the character is back where it was. With --confirm it presses Confirm and waits for the arrival, reading
  only the log while the map loads; the character stays on the other map.

--across is where in the gate to cross, in cm from its middle: the traveller comes out at the same share of the
destination gate, so choose it to land on floor.
"""
import argparse, math, sys, time

sys.dont_write_bytecode = True
import game


def gate(map_key, name):
    section = None
    for line in (game.LAUNCHER / 'Mods/Portals/maps.txt').read_text(errors='replace').splitlines():
        if line.startswith('['):
            section = line.strip('[]')
        elif section == map_key and line.startswith('portal |'):
            f = [s.strip() for s in line.split('|')]
            if name in (f[1], f[2]):
                return [float(v) for v in f[6:12]]     # gate x, y, z, front x, y, half width
    raise SystemExit(f'no portal "{name}" in section [{map_key}] of maps.txt')


ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
ap.add_argument('map')
ap.add_argument('portal')
ap.add_argument('--across', type=float, default=0.0)
ap.add_argument('--confirm', action='store_true')
a = ap.parse_args()

gx, gy, gz, fx, fy, half = gate(a.map, a.portal)
if abs(a.across) > half:
    raise SystemExit(f'--across must be within {half:.0f} of the middle')
cx, cy, z = gx - fy * a.across, gy + fx * a.across, gz + 100   # front (fx, fy), along the gate (-fy, fx)
x0, y0, z0, yaw0, pitch0, _ = game.position()
behind = (cx - fx * 200, cy - fy * 200)

start = game.mark()
game.move(cx + fx * 500, cy + fy * 500, z)
time.sleep(0.12)
game.move(*behind, z)
time.sleep(0.2)
x, y = game.position()[:2]
moved_by_mod = math.dist((x, y), behind) > 400
if not moved_by_mod:
    game.move(x0, y0, z0, yaw0, pitch0)   # a gate in the air has no floor under it
time.sleep(3)
said = game.since(start, r'\[Portals\]')
print('\n'.join(said) or 'the mod logged nothing: is the gate powered, and was the character on this map?')

if any('asked the game to travel' in l for l in said):
    if a.confirm:
        if 'CONFIRMED' not in game.lua('confirmTravel()'):
            raise SystemExit('FAIL: the travel dialog is not open')
        end = r'came out of|was not found in the new map|way out is blocked|new map never came'
        arrived = game.wait_for(start, end, 300)
        print('\n'.join(game.since(start, r'\[Portals\].*(confirmed|' + end + ')')))
        if not any('came out of' in l for l in arrived):
            raise SystemExit('FAIL: no arrival')
        time.sleep(8)   # the new map settles before the next chunk
        print('PASS: arrived on the other map')
    else:
        print(game.lua('closeWindow()'))
        cancelled = game.wait_for(start, r'travel was cancelled, nothing was taken', 20)
        print('\n'.join(cancelled))
        if not cancelled:
            raise SystemExit('FAIL: no cancel line')
        print('PASS: the game asked to travel, and the cancel cost nothing')
elif moved_by_mod and any(' crossed ' in l for l in said):
    print(f'PASS: same-map trip, came out at {x:.0f} {y:.0f}; putting the character back')
    game.move(x0, y0, z0, yaw0, pitch0)
else:
    if moved_by_mod:
        game.move(x0, y0, z0, yaw0, pitch0)
    raise SystemExit('FAIL: no trip')
