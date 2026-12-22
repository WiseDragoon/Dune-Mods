"""The vaults and climbs: windows of the user's motions, their own flight and travel replaced by the mod's path.

A clip's pose is relative to the capsule, which Scripts/vault.lua carries over the obstacle (OVER), up onto it, where
the run goes on (ONTO), or up to stand on something high (CLIMB_RUN, CLIMB_SPRINT). So the motion's own travel and height
are dropped or set against that path, and the hands are put on the obstacle's top.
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


def lua(program, read=float):
    """What a Lua program prints, line by line, each word read as `read` says, with the mod's vault.lua as `v`."""
    out = subprocess.run(['lua5.4', '-e', f"local v = dofile('{MOD}/Scripts/vault.lua')\n{program}"], check=True,
                         capture_output=True, text=True).stdout
    return [tuple(map(read, line.split())) for line in out.split('\n') if line]


def rest(rig, bone):
    """Where the bone is in the standing character, in component space."""
    return rig.pose(rig.rest)[rig.index[bone]][1]


class Window:
    """A clip is the source from FIRST to LAST seconds, at the source's own pace, one key per frame."""
    height = RAIL                    # of the obstacle the clip is made to fit
    speed = 485                      # of the run it is made for

    @property
    def keys(self):
        return int(round((self.LAST - self.FIRST) * FPS)) + 1

    def seconds(self, part):
        return self.FIRST + (self.LAST - self.FIRST) * part

    def part(self, seconds):
        return (seconds - self.FIRST) / (self.LAST - self.FIRST)

    def hands(self, part):
        """[(side, (cm left of the path, past the near face, above the top), weight)] of the hands put on the obstacle."""
        return [('l', self.hand, plant_weight(part, self.plant))]


class Over(Window):
    """The side vault over a railing: take off, legs over, landing."""
    name = 'A_IM_Vault_Side_LeftHand01'
    motion = 'vaulting-test-1.fbx'
    kind = 'over'
    plant = (0.22, 0.34, 0.62, 0.76)  # the part of the vault: the hand starts down, is down, lets go, is free
    # where the left hand rests on the obstacle: cm left of the path, past its near face, above its top (to the wrist)
    hand = (24.0, 20.0, 5.0)
    FIRST, CREST, LAST = 0.7, 1.65, 2.1  # seconds of the source
    PELVIS_AT_CREST = 48.0           # cm above the capsule's bottom (101.9 standing)
    LEG_KICK = 45.0                  # degrees the hips roll at the crest, to swing the legs out to the side and up

    def edit(self, retarget, part, capsule, face):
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
    kind = 'onto'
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

    def edit(self, retarget, part, capsule, face):
        """The source's heights, its box brought to this obstacle's height by the crest. It jumps high over the box, so
        here the hips rise less (HIPS) and no foot goes much above SKIM over the top. Once it lands, the lowest sole is
        on the capsule's bottom."""
        rig, seconds, up = retarget.rig, self.seconds(part), capsule[1]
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
                edit.shift_foot(side, (0, 0, self.SKIM * np.tanh(sole / self.SKIM) - sole))
            elif seconds > self.CREST:  # over the top by now: not into it
                edit.shift_foot(side, (0, 0, -sole))
        return edit


class Climb(Window):
    """Up something up to half a wall high: leap, hands on the top, over its edge, crouch, stand up. The capsule hangs
    under the top and comes up over the edge (vault.lua's CLIMBS, which also gives the clip's length and when the top is
    taken, passed and stood on). Up to the edge the body is placed by the source, under its hand while the hands carry
    it. On top its arms and back are the source's, but the hips follow a curve of their own and the feet stay where they
    will stand: the source's heights wander there, and its feet shuffle. It crouches from there to RISE, where the clip
    goes straight from the one pose to the other in the time left for it."""
    height = 189.0                   # the half wall
    ANKLE = 5.0                      # how high the source's ankles stand over what they rest on
    WRIST, SIDE = 4.0, 28.0          # a planted wrist: cm over the top and past the face, and to either side
    BACK = 8.0                       # below the top, an ankle stays this far before the face
    CROUCH = 45.0                    # cm from the top up to the pelvis, crouched on it

    def __init__(self):
        (self.length, grab, over, down), = lua(f'local c = v.CLIMBS.{self.kind}; print(c.length, c.grab, c.over, c.down)')
        self.GRAB, self.OVER, self.DOWN = self.FIRST + grab, self.FIRST + over, self.FIRST + down

    @property
    def keys(self):
        return int(round(self.length * FPS)) + 1

    def seconds(self, part):
        at, down, crouch = part * self.length, self.DOWN - self.FIRST, self.crouch
        if at <= down:
            return self.FIRST + at
        if at <= down + crouch:
            return self.DOWN + (at - down) / crouch * (self.RISE - self.DOWN)
        return self.RISE + (at - down - crouch)

    @property
    def crouch(self):
        """The seconds of the clip the crouch gets."""
        return self.length - (self.DOWN - self.FIRST) - (self.LAST - self.RISE)

    def posed(self, retarget, seconds, pelvis):
        if self.DOWN < seconds < self.RISE:
            return retarget.blend(self.DOWN, self.RISE, (seconds - self.DOWN) / (self.RISE - self.DOWN), pelvis)
        return retarget.pose(seconds, pelvis)

    def hands(self, part):
        return [(side, ((1 if side == 'l' else -1) * self.SIDE, self.WRIST, self.WRIST),
                 plant_weight(self.seconds(part), times)) for side, times in self.HANDS.items()]

    def edit(self, retarget, part, capsule, face):
        rig, seconds = retarget.rig, self.seconds(part)
        source = retarget.motion.at(seconds)
        theirs = {name: SWAP @ source[name][1] for name in ('Pelvis', 'L_Wrist')}
        standing = rest(rig, 'pelvis')
        ahead, up = capsule[0] - face, capsule[1] - self.height  # the capsule, from the face and from the top
        leap = smooth((seconds - self.FIRST) / (self.GRAB - self.FIRST))
        onto = smooth((seconds - self.OVER) / (self.DOWN - self.OVER))
        # the pelvis, from the face and from the top: as over the source's ground at first, then as under its hand, then
        # on the curve from the crouch to standing
        ground = theirs['Pelvis'][2] - self.ANKLE + rest(rig, 'foot_l')[2] - self.height
        hung = theirs['Pelvis'][2] - theirs['L_Wrist'][2] + self.WRIST
        high = ground + (hung - ground) * leap
        rise = smooth((seconds - self.RISE) / (self.LAST - self.RISE))
        high += (self.CROUCH + (standing[2] - self.CROUCH) * rise - high) * onto
        near = ahead + (theirs['Pelvis'][1] - self.FACE - ahead) * leap
        near += (ahead - near) * onto  # centred on the capsule by the time the feet are down
        pelvis = np.array([standing[0], standing[1] + near - ahead, high - up])
        edit = retarget.edit(*self.posed(retarget, seconds, pelvis))
        _, last = retarget.pose(self.LAST, pelvis)
        sole = lambda side: up + min(edit.at(f'{b}_{side}')[1][2] - rest(rig, f'{b}_{side}')[2] for b in ('foot', 'ball'))
        # how far past the face a joint under the top is
        past = lambda bone: ahead + edit.at(bone)[1][1] if up + edit.at(bone)[1][2] < 0 else -np.inf
        for side in 'lr':
            if onto > 0:  # the foot goes where it will stand, and stays
                ankle = edit.at(f'foot_{side}')[1]
                stands = last[rig.index[f'foot_{side}']][1]  # sideways too: the source's feet cross over there
                spot = np.array([stands[0], stands[1], rest(rig, f'foot_{side}')[2] - up])
                edit.shift_foot(side, (spot - ankle) * onto, knee_in_front=True)
            if seconds < self.OVER:  # nothing into the face on the way up
                for _ in range(4):  # the knee only goes about half as far as the ankle
                    over = max(past(f'foot_{side}') + self.BACK, past(f'calf_{side}'))
                    if over > 0:
                        edit.shift_foot(side, (0, -over, 0), knee_in_front=True)
            elif sole(side) < 0 and ahead + edit.at(f'foot_{side}')[1][1] > 0:  # over it: not into the top
                edit.shift_foot(side, (0, 0, -sole(side)), knee_in_front=True)
        return edit


class ClimbRun(Climb):
    """At a run."""
    name = 'A_IM_Climb_HalfWall_Run_01'
    motion = 'half-wall-climbing-test.fbx'
    kind = 'run'
    FIRST, RISE, LAST = 0.65, 2.4, 2.75  # seconds of the source
    FACE = 208.0                         # the source's own wall face, cm ahead
    HANDS = {'l': (0.75, 0.95, 1.4, 1.55), 'r': (0.75, 0.95, 1.25, 1.4)}  # starts down, is down, lets go, is free


class ClimbSprint(Climb):
    """At a sprint."""
    name = 'A_IM_Climb_HalfWall_Spr_01'
    motion = 'half-wall-climbing-running-test.fbx'
    kind = 'sprint'
    speed = 786
    FIRST, RISE, LAST = 0.65, 2.4, 2.75
    FACE = 425.0
    HANDS = {'l': (0.8, 1.0, 1.5, 1.65), 'r': (0.8, 1.0, 1.4, 1.55)}


OVER, ONTO, CLIMB_RUN, CLIMB_SPRINT = Over(), Onto(), ClimbRun(), ClimbSprint()


def plant_weight(part, plant):
    start, down, lets_go, free = plant
    return smooth((part - start) / (down - start)) * (1 - smooth((part - lets_go) / (free - lets_go)))


def keys(retarget, vault):
    """[(local transforms, component space pose)] for every key of the clip; retarget's motion is vault.motion."""
    face, _, capsule = path(vault.keys, vault.kind, vault.speed, vault.height)
    out = []
    for k in range(vault.keys):
        part = k / (vault.keys - 1)
        edit = vault.edit(retarget, part, capsule[k], face)
        ahead, up = capsule[k]
        for side, (left, past, above), weight in vault.hands(part):
            if weight > 0:
                edit.reach(side, np.array([left, face + past - ahead, vault.height + above - up]), weight)
        out.append(edit.done())
    return out


def source_pose(retarget, vault, key):
    """The source's joints at a key, about its pelvis, in game space."""
    world = retarget.motion.at(vault.seconds(key / (vault.keys - 1)))
    pelvis = SWAP @ world['Pelvis'][1]
    return lambda name: SWAP @ world[name][1] - pelvis


def path(count, kind='over', speed=485, height=RAIL, depth=55, halfheight=92):
    """(face, duration, [(ahead, up) of the capsule at `count` even times of a vault]), from the mod's own vault.lua.
    Up onto something: the path to its crest, then on over the top at the pace the mod holds the character to."""
    lines = lua(f'''
local me = {{ speed = {speed}, radius = 36, halfHeight = {halfheight} }}
local face, kind = v.reach(me), '{kind}'
local depth = kind == 'onto' and v.AS_DEEP or {depth} + 5
local found = {{ distance = face, face = face, height = {height}, lip = {height}, depth = depth, floor = 0, onto = kind == 'onto',
    climb = v.CLIMBS[kind] and kind, stand = face + 15, middle = face + 2 + depth / 2,
    landing = face + 2 + depth + me.radius + 10 }}
local p = v.plan(found, me)
print(face, p.duration)
for i = 0, {count - 1} do
    local t = p.duration * i / {count - 1}
    if kind ~= 'onto' or t <= p.letGo then print(v.at(p, t)) else
        local x, step = v.at(p, p.letGo), (t - p.letGo) / 200
        for j = 1, 200 do x = x + v.pace((j - 0.5) * step) * step end
        print(x, {height})
    end
end''')
    face, duration = lines[0]
    return face, duration, lines[1:count + 1]
