"""The rolls (Scripts/roll.lua): windows of the user's motions, played on the spot while the game's dodge and then the mod
carry the capsule. The lowest part of the body rests on the floor at every key, but for the forward roll's dive. The
right roll is the left one in a mirror; the diagonals are the forward and back rolls turned."""
import numpy as np

from retarget import SWAP
from vault_clip import FPS, MOD, lua, rest, smooth

# cm from a bone to the outside of the body around it; the feet's come from the standing pose
THICK = {'head': 9, 'neck_01': 7, 'spine_05': 13, 'spine_03': 13, 'spine_01': 12, 'pelvis': 12, 'upperarm': 6,
         'lowerarm': 4, 'hand': 3, 'thigh': 9, 'calf': 6}
CROWN, CROWN_THICK = 12.0, 9.0  # cm: the top of the skull stands this far over the head bone, and is this thick
LIMBS = ('lowerarm', 'hand', 'calf', 'foot', 'ball')  # what bends out of the floor's way, rather than lift the body
SPIKE = 5  # keys: a limb that lifts the body for fewer than these is bent out of the way instead
# the same for the source's joints
SOURCE_THICK = {'Head': 18, 'Neck': 7, 'Spine3': 13, 'Spine2': 13, 'Spine1': 12, 'Pelvis': 12, 'Shoulder': 6,
                'Elbow': 4, 'Wrist': 3, 'Hip': 9, 'Knee': 6, 'Ankle': 8, 'Foot': 2}


def swapped(name):
    return {'L_': 'R_', 'R_': 'L_'}.get(name[:2], name[:2]) + name[2:]


class Mirrored:
    """A motion seen in a mirror: left and right change places."""
    ACROSS = np.diag([-1.0, 1.0, 1.0])

    def __init__(self, motion):
        self.motion = motion
        self.rest = {swapped(n): self.ACROSS @ p for n, p in motion.rest.items()}

    def at(self, seconds):
        m = self.ACROSS
        return {swapped(n): (m @ turn @ m, m @ at) for n, (turn, at) in self.motion.at(seconds).items()}


class Roll:
    """One clip: the source from FIRST seconds on, as long as roll.lua says."""

    def __init__(self, way, name, length, motion, first, turn=0.0, mirrored=False, dive=None):
        self.way, self.name, self.length, self.motion = way, name, length, motion
        self.first, self.turn, self.mirrored = first, turn, mirrored
        self.dive = dive  # (from, to, most cm off the floor) in source seconds: it may leave the floor there

    @property
    def keys(self):
        return int(round(self.length * FPS)) + 1

    def seconds(self, key):
        return self.first + self.length * key / (self.keys - 1)


# way: (motion file, where its window starts, and what differs)
SOURCES = {
    'front': ('roll-forward.fbx', 0.45, {'dive': (0.45, 1.0, 20.0)}),
    'front_right': ('roll-forward.fbx', 0.45, {'dive': (0.45, 1.0, 20.0), 'turn': 45.0}),
    'right': ('roll-left.fbx', 0.65, {'mirrored': True}),
    'back_right': ('roll-back.fbx', 0.5, {'turn': -45.0}),
    'back': ('roll-back.fbx', 0.5, {}),
    'back_left': ('roll-back.fbx', 0.5, {'turn': 45.0}),
    'left': ('roll-left.fbx', 0.65, {}),
    'front_left': ('roll-forward.fbx', 0.45, {'dive': (0.45, 1.0, 20.0), 'turn': -45.0}),
}


def rolls():
    clips = lua(f"""local r = dofile('{MOD}/Scripts/roll.lua')
for _, way in ipairs(r.WAYS) do print(way, r.CLIPS[way].name, r.CLIPS[way].length) end""", str)
    return [Roll(way, name, float(length), *SOURCES[way][:2], **SOURCES[way][2]) for way, name, length in clips]


def points(rig, pose):
    """(cm above the floor, bone) of the outside of the body under every part of it."""
    for bone, thick in THICK.items():
        for name in (bone, f'{bone}_l', f'{bone}_r'):
            if name in rig.index:
                yield pose[rig.index[name]][1][2] - thick, name
    for side in 'lr':
        for bone in (f'foot_{side}', f'ball_{side}'):
            yield pose[rig.index[bone]][1][2] - rest(rig, bone)[2], bone
    turn, at = pose[rig.index['head']]
    standing = rig.pose(rig.rest)[rig.index['head']][0]
    yield (at + turn @ standing.T @ np.array([0.0, 0.0, CROWN]))[2] - CROWN_THICK, 'crown'


def lowest(rig, pose, body_only=False):
    return min(cm for cm, bone in points(rig, pose) if not body_only or not bone.startswith(LIMBS))


def without_spikes(values):
    """Each value no higher than what some SPIKE keys in a row around it all reach."""
    half, edge = SPIKE // 2, lambda a: np.pad(a, SPIKE // 2, mode='edge')
    windows = lambda a: np.lib.stride_tricks.sliding_window_view(edge(a), 2 * half + 1)
    return windows(windows(values).min(axis=1)).max(axis=1)


def clear_floor(retarget, local, pose):
    """Bends a leg or an arm up whose foot or hand is under the floor."""
    rig = retarget.rig
    edit = retarget.edit(local, pose)
    for side in 'lr':
        sole = min(edit.at(f'{b}_{side}')[1][2] - rest(rig, f'{b}_{side}')[2] for b in ('foot', 'ball'))
        if sole < 0:
            edit.shift_foot(side, (0, 0, -sole))
        under = edit.at(f'hand_{side}')[1][2] - THICK['hand']
        if under < 0:
            edit.bend(f'upperarm_{side}', f'lowerarm_{side}', f'hand_{side}',
                      edit.at(f'hand_{side}')[1] - np.array([0.0, 0.0, under]))
    return edit.done()


def source_low(motion, seconds):
    world = motion.at(seconds)
    return min((SWAP @ at)[2] - SOURCE_THICK[name.split('_')[-1]] for name, (_, at) in world.items()
               if name.split('_')[-1] in SOURCE_THICK)


def posed(retarget, roll, seconds, height, turn=None):
    """The source's pose at `seconds` with the pelvis `height` cm up, over the capsule's centre, turned `turn` degrees
    (the roll's own turn if not said)."""
    turn = roll.turn if turn is None else turn
    standing = rest(retarget.rig, 'pelvis')
    local, pose = retarget.pose(seconds, np.array([standing[0], standing[1], height]))
    if not turn:
        return local, pose
    angle = np.radians(turn)  # facing +Y, left +X: a turn to the right takes +Y towards -X
    about = np.array([[np.cos(angle), -np.sin(angle), 0], [np.sin(angle), np.cos(angle), 0], [0, 0, 1]])
    edit = retarget.edit(local, pose)
    edit.turn('pelvis', about @ edit.at('pelvis')[0])
    return edit.done()


def keys(retarget, roll):
    """[(local transforms, component space pose)] for every key of the clip; retarget's motion is roll.motion."""
    from retarget import Retarget
    if roll.mirrored:
        retarget = Retarget(retarget.rig, Mirrored(retarget.motion))
    rig, motion, count = retarget.rig, retarget.motion, roll.keys
    times = [roll.seconds(k) for k in range(count)]
    standing = rest(rig, 'pelvis')[2]
    trial = [posed(retarget, roll, t, standing)[1] for t in times]
    # the pelvis's height that puts the lowest of the body on the floor, and the same for the body without its limbs
    floored = np.array([standing - lowest(rig, pose) for pose in trial])
    body = np.array([standing - lowest(rig, pose, body_only=True) for pose in trial])
    height = without_spikes(floored)
    if roll.dive:
        start, stop, most = roll.dive
        ground = min(source_low(motion, t) for t in times)
        for k, t in enumerate(times):
            within = smooth((t - start) / 0.15) * (1 - smooth((t - stop + 0.15) / 0.15))
            height[k] += within * min(most, max(0.0, source_low(motion, t) - ground))
    for _ in range(2):  # the lowest point moves from limb to limb: no jolts where it does
        height[1:-1] = (height[:-2] + 2 * height[1:-1] + height[2:]) / 4
    height = np.maximum(height, body - 1.0)  # smoothing must not sink it
    return [clear_floor(retarget, *posed(retarget, roll, t, h)) for t, h in zip(times, height)]
