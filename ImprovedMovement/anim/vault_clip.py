"""The two vaults: windows of the user's motions, their own flight and travel replaced by the mod's path.

A clip's pose is relative to the capsule, which Scripts/vault.lua carries over the obstacle (OVER) or up onto it, where
the run goes on (ONTO). So the motion's own travel and height are dropped, only the pelvis is set against the capsule's
bottom, and the left hand is put on the obstacle's top.
"""
import pathlib
import subprocess

import numpy as np

from retarget import SWAP

FPS = 30
RAIL = 108.0                         # the obstacle the clips are made for: the atreides railing
MOD = pathlib.Path(__file__).resolve().parent.parent


def smooth(x):
    x = min(1.0, max(0.0, x))
    return x * x * (3 - 2 * x)


def rest(rig, bone):
    """Where the bone is in the standing character, in component space."""
    return rig.pose(rig.rest)[rig.index[bone]][1]


class Window:
    """A clip is the source from FIRST to LAST seconds, at the source's own pace, one key per frame."""
    height = RAIL                    # of the obstacle the clip is made to fit

    @property
    def keys(self):
        return int(round((self.LAST - self.FIRST) * FPS)) + 1

    def seconds(self, part):
        return self.FIRST + (self.LAST - self.FIRST) * part

    def part(self, seconds):
        return (seconds - self.FIRST) / (self.LAST - self.FIRST)


class Over(Window):
    """The side vault over a railing: take off, legs over, landing."""
    name = 'A_IM_Vault_Side_LeftHand01'
    motion = 'vaulting-test-1.fbx'
    onto = False
    plant = (0.22, 0.34, 0.62, 0.76)  # the part of the vault: the hand starts down, is down, lets go, is free
    # where the left hand rests on the obstacle: cm left of the path, past its near face, above its top (to the wrist)
    hand = (24.0, 20.0, 5.0)
    FIRST, CREST, LAST = 0.7, 1.65, 2.1  # seconds of the source
    PELVIS_AT_CREST = 48.0           # cm above the capsule's bottom (101.9 standing)
    LEG_KICK = 45.0                  # degrees the hips roll at the crest, to swing the legs out to the side and up

    def edit(self, retarget, part, up):
        rig, seconds = retarget.rig, self.seconds(part)
        standing = rest(rig, 'pelvis')
        half = (self.CREST - self.FIRST) if seconds < self.CREST else (self.LAST - self.CREST)
        weight = 0.5 + 0.5 * np.cos(np.pi * min(1.0, abs(seconds - self.CREST) / half))
        pelvis = np.array([standing[0], standing[1], standing[2] + (self.PELVIS_AT_CREST - standing[2]) * weight])
        local, pose = retarget.pose(seconds, pelvis)
        edit = retarget.edit(local, pose)
        angle = np.radians(self.LEG_KICK * weight)  # about the forward axis; the spine keeps its direction
        roll = np.array([[np.cos(angle), 0, np.sin(angle)], [0, 1, 0], [-np.sin(angle), 0, np.cos(angle)]])
        spine = pose[rig.index['spine_01']][0]
        edit.turn('pelvis', roll @ pose[rig.index['pelvis']][0])
        edit.turn('spine_01', spine)
        return edit


class Onto(Window):
    """Up onto something deep and on: take off, left hand on it, through the air, one foot down and into the run."""
    name = 'A_IM_Vault_Onto_LeftHand01'
    motion = 'vaulting-test-not-over-2.fbx'
    onto = True
    # Scripts/vault.lua's ONTO_TIME is this window, and ONTO_RISE after FIRST the capsule reaches the top, at CREST
    FIRST, CREST, LAST = 0.65, 1.15, 2.15
    height = 93.0                    # the crates and containers got up onto are mostly 78 to 108 cm
    BOX, ANKLE = 80.0, 5.0           # the source's own box top, and how high its ankles stand over what they rest on
    LAND = (1.55, 1.78)              # over this the pelvis goes over to "the lowest foot on the capsule's bottom"
    HIPS = (50.0, 45.0)              # over the top, above the first the hips rise at most the second more
    SKIM = 30.0
    HAND = (0.65, 0.75, 0.86, 1.0)   # source seconds: the hand starts down, is down, lets go, is free
    hand = (30.0, 10.0, 5.0)

    @property
    def plant(self):
        return tuple(self.part(seconds) for seconds in self.HAND)

    def edit(self, retarget, part, up):
        """The source's heights, its box brought to this obstacle's height by the crest. It jumps high over the box, so
        here the hips rise less (HIPS) and no foot goes much above SKIM over the top. Once it lands, the lowest sole is
        on the capsule's bottom."""
        rig, seconds = retarget.rig, self.seconds(part)
        standing = rest(rig, 'pelvis')
        high = (SWAP @ retarget.motion.at(seconds)['Pelvis'][1])[2] - self.ANKLE + rest(rig, 'foot_l')[2]
        high += (self.height - self.BOX) * smooth((seconds - self.FIRST) / (self.CREST - self.FIRST)) - up
        pelvis = np.array([standing[0], standing[1], high])
        local, pose = retarget.pose(seconds, pelvis)
        low = min(pose[rig.index[b]][1][2] - rest(rig, b)[2] for b in ('foot_l', 'foot_r', 'ball_l', 'ball_r'))
        pelvis[2] -= low * smooth((seconds - self.LAND[0]) / (self.LAND[1] - self.LAND[0]))
        level, room = self.HIPS  # after the landing's rule, or that lifts the body again for the foot the cap put low
        over = up + pelvis[2] - self.height - level
        if over > 0:
            pelvis[2] -= over - room * np.tanh(over / room)
        edit = retarget.edit(*retarget.pose(seconds, pelvis))
        for side in 'lr':
            sole = up - self.height + min(edit.at(f'{b}_{side}')[1][2] - rest(rig, f'{b}_{side}')[2] for b in ('foot', 'ball'))
            if sole > 0:
                edit.lower_foot(side, sole - self.SKIM * np.tanh(sole / self.SKIM))
            elif seconds > self.CREST:  # over the top by now: not into it
                edit.lower_foot(side, sole)
        return edit


OVER, ONTO = Over(), Onto()


def plant_weight(part, plant):
    start, down, lets_go, free = plant
    return smooth((part - start) / (down - start)) * (1 - smooth((part - lets_go) / (free - lets_go)))


def keys(retarget, vault):
    """[(local transforms, component space pose)] for every key of the clip; retarget's motion is vault.motion."""
    face, _, capsule = path(vault.keys, vault.onto, height=vault.height)
    out = []
    for k in range(vault.keys):
        part = k / (vault.keys - 1)
        edit = vault.edit(retarget, part, capsule[k][1])
        planted = plant_weight(part, vault.plant)
        if planted > 0:
            ahead, up = capsule[k]
            left, past, above = vault.hand
            contact = np.array([left, face + past - ahead, vault.height + above - up])
            edit.reach('l', contact, planted)
        out.append(edit.done())
    return out


def source_pose(retarget, vault, key):
    """The source's joints at a key, about its pelvis, in game space."""
    world = retarget.motion.at(vault.seconds(key / (vault.keys - 1)))
    pelvis = SWAP @ world['Pelvis'][1]
    return lambda name: SWAP @ world[name][1] - pelvis


def path(count, onto=False, speed=485, height=RAIL, depth=55, halfheight=92):
    """(face, duration, [(ahead, up) of the capsule at `count` even times of a vault]), from the mod's own vault.lua.
    `onto`: the path to its crest, then on over the top at the pace the mod holds the character to."""
    program = f'''
local v = dofile('{MOD}/Scripts/vault.lua')
local me = {{ speed = {speed}, radius = 36, halfHeight = {halfheight} }}
local face, onto = v.reach(me), {'true' if onto else 'false'}
local depth = onto and v.AS_DEEP or {depth} + 5
local found = {{ distance = face, height = {height}, depth = depth, floor = 0, onto = onto,
    middle = face + 2 + depth / 2, landing = face + 2 + depth + me.radius + 10 }}
local p = v.plan(found, me)
print(face, p.duration)
for i = 0, {count - 1} do
    local t = p.duration * i / {count - 1}
    if not onto or t <= p.letGo then print(v.at(p, t)) else
        local x, step = v.at(p, p.letGo), (t - p.letGo) / 200
        for j = 1, 200 do x = x + v.pace((j - 0.5) * step) * step end
        print(x, {height})
    end
end'''
    lines = subprocess.run(['lua5.4', '-e', program], check=True, capture_output=True, text=True).stdout.split('\n')
    face, duration = map(float, lines[0].split())
    return face, duration, [tuple(map(float, l.split())) for l in lines[1:count + 1]]
