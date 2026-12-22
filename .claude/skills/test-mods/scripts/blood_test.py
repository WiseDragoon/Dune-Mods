#!/usr/bin/env python3
"""Blood Tanks, live: add blood to one tank, see it pooled across the tanks and fed to the purifiers, put everything back.

  blood_test.py

Needs a base with Blood Tanks and blood purifiers on the current map. The steps are blood_test.lua, run one at a time
with time for the mod in between.
"""
import pathlib, re, sys, time

sys.dont_write_bytecode = True
import game

STEPS = (pathlib.Path(__file__).parent / 'blood_test.lua').read_text()


def step(mode):
    return game.lua(f"local MODE = '{mode}'\n" + STEPS, lib=False)


def state(out):
    return [l for l in out.splitlines() if re.match(r'(tanks|purifiers) \d', l)]


added = step('add')
print(added)
if 'added' not in added:
    raise SystemExit('FAIL: nothing was added')
try:
    time.sleep(5)
    fed = step('check')
    print(fed)
finally:
    print(step('restore1'))
    time.sleep(4)
    print(step('restore2'))
time.sleep(4)
after = step('check')
print(after)

full = re.search(r'purifiers (\d+), full (\d+)', fed)
low = re.search(r'each holds (\d+)', fed)
if not (full and full[1] == full[2] and int(low[1]) > 0):
    raise SystemExit('FAIL: the blood was not pooled and fed to the purifiers')
if state(after) != state(added):
    raise SystemExit('FAIL: the amounts are not back to what they were')
print('PASS: pooled across the tanks, purifiers filled, everything put back')
