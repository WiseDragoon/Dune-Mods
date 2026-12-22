"""Puts a motion made on an SMPL-H skeleton (the common output of AI motion tools) onto the player's skeleton.

The game's space is Z up, facing +Y, left +X; the FBX is Y up, facing +Z, left +X. Each mapped bone turns as its
source joint turned from the source's rest (a T-pose), after first being aligned to that rest (the game's is an A-pose).
"""
import numpy as np

from rig import matrix, quaternion

SWAP = np.array([[1.0, 0, 0], [0, 0, 1], [0, 1, 0]])  # FBX (x, y, z) -> game (x, z, y)

# game bone: (source joint, how the two rest poses are lined up)
#   None: they already match; (child, source child): swing the bone's direction; 'forearm', 'hand': direction and palm
BODY = {'pelvis': ('Pelvis', None), 'head': ('Head', None), 'neck_01': ('Neck', None)}
SPINE = {'spine_01': ('Spine1', 'Spine1'), 'spine_02': ('Spine1', 'Spine2'), 'spine_03': ('Spine2', 'Spine2'),
         'spine_04': ('Spine2', 'Spine3'), 'spine_05': ('Spine3', 'Spine3'), 'neck_02': ('Neck', 'Head')}


def mapping():
    out = dict(BODY)
    for side, source in (('l', 'L'), ('r', 'R')):
        out.update({
            f'clavicle_{side}': (f'{source}_Collar', None),
            f'upperarm_{side}': (f'{source}_Shoulder', (f'lowerarm_{side}', f'{source}_Elbow')),
            f'lowerarm_{side}': (f'{source}_Elbow', 'forearm'),
            f'hand_{side}': (f'{source}_Wrist', 'hand'),
            f'thigh_{side}': (f'{source}_Hip', (f'calf_{side}', f'{source}_Knee')),
            f'calf_{side}': (f'{source}_Knee', (f'foot_{side}', f'{source}_Ankle')),
            f'foot_{side}': (f'{source}_Ankle', None),
            f'ball_{side}': (f'{source}_Foot', None),
        })
        for finger in ('index', 'middle', 'ring', 'pinky', 'thumb'):
            name = finger.title()
            for n in (1, 2, 3):
                a, b = (n, n + 1) if n < 3 else (2, 3)  # the tip bone follows the one before
                out[f'{finger}_0{n}_{side}'] = (f'{source}_{name}{n}',
                                                (f'{finger}_0{b}_{side}', f'{source}_{name}{b}', f'{finger}_0{a}_{side}', f'{source}_{name}{a}'))
    return out


KNEE_SAY = 10.0  # cm: how far off its line a knee must be before the side it is on counts for more than the front


def unit(v):
    return v / np.linalg.norm(v)


def swing(a, b):
    """The smallest rotation that turns direction a into direction b."""
    a, b = unit(a), unit(b)
    axis, cos = np.cross(a, b), float(np.dot(a, b))
    k = np.array([[0, -axis[2], axis[1]], [axis[2], 0, -axis[0]], [-axis[1], axis[0], 0]])
    return np.eye(3) + k + k @ k / (1 + cos)


def frame(along, across):
    x = unit(along)
    z = unit(np.cross(x, across))
    return np.column_stack([x, np.cross(z, x), z])


def halfway(a, b):
    q, r = quaternion(a), quaternion(b)
    return matrix(q + (r if np.dot(q, r) >= 0 else -r))


def between(a, b, part):
    """The rotation `part` of the way from a to b."""
    q, r = quaternion(a), quaternion(b)
    r = r if np.dot(q, r) >= 0 else -r
    return matrix(q + (r - q) * part)


class Retarget:
    def __init__(self, rig, motion):
        self.rig, self.motion = rig, motion
        self.rest = rig.pose(rig.rest)
        self.source_rest = {name: SWAP @ p for name, p in motion.rest.items()}
        self.map = {name: (source, self._align(name, source, how)) for name, (source, how) in mapping().items()}

    def _align(self, bone, source, how):
        if how is None:
            return np.eye(3)
        ours = lambda name: self.rest[self.rig.index[name]][1]
        theirs = self.source_rest.__getitem__
        if how in ('forearm', 'hand'):  # the direction, and the palm's across, which fixes the twist
            side, other = bone[-1], source[0]
            across = ours(f'index_01_{side}') - ours(f'pinky_01_{side}')
            their_across = theirs(f'{other}_Index1') - theirs(f'{other}_Pinky1')
            if how == 'forearm':
                along = ours(f'hand_{side}') - ours(bone)
                their_along = theirs(f'{other}_Wrist') - theirs(source)
            else:
                along = ours(f'middle_01_{side}') - ours(bone)
                their_along = theirs(f'{other}_Middle1') - theirs(source)
            return frame(their_along, their_across) @ frame(along, across).T
        child, source_child = how[0], how[1]
        start, source_start = how[2:] if len(how) > 2 else (bone, source)
        return swing(ours(child) - ours(start), theirs(source_child) - theirs(source_start))

    def pose(self, seconds, pelvis):
        """Local (rotation, translation) of every bone and virtual bone at `seconds`, with the pelvis at `pelvis` (game
        space; the character's feet are the origin)."""
        rig = self.rig
        world = self.motion.at(seconds)
        turned = {name: SWAP @ rotation @ SWAP.T for name, (rotation, _) in world.items()}
        local, pose = list(rig.rest), []
        for i, name in enumerate(rig.bones):
            p = rig.parent[i]
            above = pose[p] if p >= 0 else (np.eye(3), np.zeros(3))
            turn, offset = rig.rest[i]
            if name in SPINE:
                a, b = SPINE[name]
                turn = above[0].T @ halfway(turned[a], turned[b]) @ self.rest[i][0]
            elif name in self.map:
                source, align = self.map[name]
                turn = above[0].T @ turned[source] @ align @ self.rest[i][0]
            if name == 'pelvis':
                offset = above[0].T @ (pelvis - above[1])
            local[i] = (turn, offset)
            pose.append((above[0] @ turn, above[1] + above[0] @ offset))

        self._helpers(local, pose)
        return local, pose

    def _helpers(self, local, pose):
        """The IK helper bones follow the feet and hands, or the game's foot and hand IK would pull the limbs back;
        then the virtual bones, each its target as seen from its source."""
        rig = self.rig

        def follow(bone, target, offset=np.eye(3)):
            i = rig.index[bone]
            p = rig.parent[i]
            turn, position = pose[rig.index[target]]
            turn = turn @ offset
            local[i] = (pose[p][0].T @ turn, pose[p][0].T @ (position - pose[p][1]))
            pose[i] = (turn, position)
        for bone, target in (('ik_foot_l', 'foot_l'), ('ik_foot_r', 'foot_r')):
            # the IK feet keep their rest turn against the feet (9 degrees), as in the game's clips
            follow(bone, target, self.rest[rig.index[target]][0].T @ self.rest[rig.index[bone]][0])
        for bone, target in (('ik_hand_gun', 'hand_r'), ('ik_hand_r', 'hand_r'), ('ik_hand_l', 'hand_l')):
            follow(bone, target)
        del local[len(rig.bones):]
        for k in sorted(rig.virtual):
            source, target = rig.virtual[k]
            local.append((pose[source][0].T @ pose[target][0], pose[source][0].T @ (pose[target][1] - pose[source][1])))

    def blend(self, first, second, part, pelvis):
        """pose(), but `part` of the way from the source's pose at `first` seconds to that at `second`."""
        a, b = (self.pose(seconds, pelvis)[0] for seconds in (first, second))
        local = [(between(p[0], q[0], part), p[1] + (q[1] - p[1]) * part) for p, q in zip(a, b)]
        return local, self.rig.pose(local[:len(self.rig.bones)])

    def edit(self, local, pose):
        return Edit(self, local, pose)


class Edit:
    """Changes to one retargeted pose: turn a bone in component space, bring a hand to a point, or move a foot."""

    def __init__(self, retarget, local, pose):
        self.retarget, self.local, self.pose = retarget, local, pose

    def turn(self, bone, rotation):
        """Gives the bone this component space rotation; its children come along."""
        rig = self.retarget.rig
        i = rig.index[bone]
        p = rig.parent[i]
        self.local[i] = (self.pose[p][0].T @ rotation, self.local[i][1])
        self.pose[:] = rig.pose(self.local[:len(rig.bones)])

    def at(self, bone):
        return self.pose[self.retarget.rig.index[bone]]

    def bend(self, upper, lower, end, goal, front=None):
        """Two bone IK: the joint `end` goes to `goal`, or as near as the limb reaches. The middle joint stays on the
        side it is on; with `front` (cm towards the side it should be on) it goes there when the limb is nearly straight,
        where the side it is on says little."""
        shoulder, elbow, wrist = self.at(upper)[1], self.at(lower)[1], self.at(end)[1]
        a, b = np.linalg.norm(elbow - shoulder), np.linalg.norm(wrist - elbow)
        distance = min(max(np.linalg.norm(goal - shoulder), abs(a - b) + 0.1), a + b - 0.1)
        direction = unit(goal - shoulder)
        side = elbow - shoulder
        if front is not None:
            line = unit(wrist - shoulder)
            side = side - line * np.dot(side, line) + front
        pole = side - direction * np.dot(side, direction)
        cos = (a * a + distance * distance - b * b) / (2 * a * distance)
        bent = shoulder + direction * a * cos + unit(pole) * a * np.sqrt(max(0.0, 1 - cos * cos))
        self.turn(upper, swing(elbow - shoulder, bent - shoulder) @ self.at(upper)[0])
        elbow, wrist = self.at(lower)[1], self.at(end)[1]
        self.turn(lower, swing(wrist - elbow, shoulder + direction * distance - elbow) @ self.at(lower)[0])

    def shift_foot(self, side, by, knee_in_front=False):
        """The foot goes `by` (cm, component space), the leg bending or straightening for it, at the angle it had.
        `knee_in_front`: a nearly straight leg bends to its thigh's own front."""
        angle, ankle = self.at(f'foot_{side}')
        thigh = f'thigh_{side}'
        rest = self.retarget.rest[self.retarget.rig.index[thigh]][0]
        front = self.at(thigh)[0] @ rest.T @ np.array([0.0, KNEE_SAY, 0.0]) if knee_in_front else None
        self.bend(thigh, f'calf_{side}', f'foot_{side}', ankle + np.array(by), front)
        self.turn(f'foot_{side}', angle)

    def reach(self, side, target, weight):
        """The hand goes `weight` of the way to `target`, palm down, fingers forward."""
        rig, rest = self.retarget.rig, self.retarget.rest
        hand = f'hand_{side}'
        wrist = self.at(hand)[1]
        self.bend(f'upperarm_{side}', f'lowerarm_{side}', hand, wrist + (target - wrist) * weight)
        flat = np.array([0.35 if side == 'l' else -0.35, 1.0, 0.0])  # fingers forward and a little out
        at = lambda name: rest[rig.index[name]][1]
        across = at(f'index_01_{side}') - at(f'pinky_01_{side}')
        down = frame(flat, np.array([-1.0 if side == 'l' else 1.0, 0.35, 0.0]))  # thumb side inwards
        level = down @ frame(at(f'middle_01_{side}') - at(hand), across).T @ rest[rig.index[hand]][0]
        self.turn(hand, between(self.at(hand)[0], level, weight))

    def done(self):
        self.retarget._helpers(self.local, self.pose)
        return self.local, self.pose
