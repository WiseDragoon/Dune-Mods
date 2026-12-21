"""The vault: a window of the user's side vault, its own flight replaced by the mod's path.

The clip's pose is relative to the capsule, which Scripts/vault.lua carries over the obstacle, so the motion's own
travel and height are dropped; only the pelvis comes down at the crest, to put the left hand on the obstacle's top.
"""
import pathlib
import subprocess

import numpy as np

FPS = 30
FIRST, CREST, LAST = 0.7, 1.65, 2.1  # seconds of the source: take off, legs over, landing
PELVIS_AT_CREST = 48.0               # cm above the capsule's bottom (101.9 standing)
LEG_KICK = 45.0                      # degrees the hips roll at the crest, to swing the legs out to the side and up
# The left hand rests on the obstacle: cm left of the path, past its near face, above its top (to the wrist).
HAND_LEFT, HAND_PAST_FACE, HAND_ABOVE = 24.0, 20.0, 5.0
PLANT = (0.22, 0.34, 0.62, 0.76)     # the part of the vault: the hand starts down, is down, lets go, is free
RAIL = 108.0                         # the obstacle the clip is made for: the atreides railing
MOD = pathlib.Path(__file__).resolve().parent.parent


def times():
    return [FIRST + i / FPS for i in range(int(round((LAST - FIRST) * FPS)) + 1)]


def smooth(x):
    x = min(1.0, max(0.0, x))
    return x * x * (3 - 2 * x)


def crest_weight(seconds):
    half = (CREST - FIRST) if seconds < CREST else (LAST - CREST)
    return 0.5 + 0.5 * np.cos(np.pi * min(1.0, abs(seconds - CREST) / half))


def plant_weight(part):
    start, down, lets_go, free = PLANT
    return smooth((part - start) / (down - start)) * (1 - smooth((part - lets_go) / (free - lets_go)))


def keys(retarget, at_crest=PELVIS_AT_CREST, kick=LEG_KICK):
    """[(local transforms, component space pose)] for every key of the clip."""
    rig = retarget.rig
    rest = rig.pose(rig.rest)[rig.index['pelvis']][1]
    face, _, capsule = path(len(times()))
    out = []
    for k, seconds in enumerate(times()):
        weight = crest_weight(seconds)
        pelvis = np.array([rest[0], rest[1], rest[2] + (at_crest - rest[2]) * weight])
        local, pose = retarget.pose(seconds, pelvis)
        edit = retarget.edit(local, pose)
        angle = np.radians(kick * weight)  # about the forward axis; the spine keeps its direction
        roll = np.array([[np.cos(angle), 0, np.sin(angle)], [0, 1, 0], [-np.sin(angle), 0, np.cos(angle)]])
        spine = pose[rig.index['spine_01']][0]
        edit.turn('pelvis', roll @ pose[rig.index['pelvis']][0])
        edit.turn('spine_01', spine)
        planted = plant_weight(k / (len(times()) - 1))
        if planted > 0:
            ahead, up = capsule[k]
            contact = np.array([HAND_LEFT, face + HAND_PAST_FACE - ahead, RAIL + HAND_ABOVE - up])
            edit.reach('l', contact, planted)
        out.append(edit.done())
    return out


def path(count, speed=485, height=108, depth=55, halfheight=92):
    """(ahead, up) of the capsule at `count` even times of a vault, from the mod's own vault.lua."""
    program = f'''
local v = dofile('{MOD}/Scripts/vault.lua')
local me = {{ speed = {speed}, radius = 36, halfHeight = {halfheight} }}
local face = me.radius + me.speed * v.LEAD
local measured = {depth} + 5
local found = {{ distance = face, height = {height}, depth = measured, floor = 0,
    middle = face + 2 + measured / 2, landing = face + 2 + measured + me.radius + 10 }}
local p = v.plan(found, me)
print(face, p.duration)
for i = 0, {count - 1} do print(v.at(p, p.duration * i / {count - 1})) end'''
    lines = subprocess.run(['lua5.4', '-e', program], check=True, capture_output=True, text=True).stdout.split('\n')
    face, duration = map(float, lines[0].split())
    return face, duration, [tuple(map(float, l.split())) for l in lines[1:count + 1]]
