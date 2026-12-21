"""The player's skeleton and a template clip, read from the game's own files (never kept in the repository)."""
import struct

import numpy as np

from uasset import Package, Reader, transform

SKELETON = 'DuneSandbox/Content/Dune/Characters/Mannequin/Rigupdate_01/SKEL_SK_Mannequin_Skeleton_Update'
TEMPLATE = 'DuneSandbox/Content/Dune/Animations/Humans/Common/NoWeapon/A_Human_Climb_Mantle_Up_01'


def matrix(q):
    x, y, z, w = np.array(q) / np.linalg.norm(q)
    return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                     [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                     [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


def quaternion(m):
    """(x, y, z, w) of a rotation matrix."""
    w = np.sqrt(max(0.0, 1 + m[0, 0] + m[1, 1] + m[2, 2])) / 2
    x = np.copysign(np.sqrt(max(0.0, 1 + m[0, 0] - m[1, 1] - m[2, 2])) / 2, m[2, 1] - m[1, 2])
    y = np.copysign(np.sqrt(max(0.0, 1 - m[0, 0] + m[1, 1] - m[2, 2])) / 2, m[0, 2] - m[2, 0])
    z = np.copysign(np.sqrt(max(0.0, 1 - m[0, 0] - m[1, 1] + m[2, 2])) / 2, m[1, 0] - m[0, 1])
    q = np.array([x, y, z, w])
    return q / np.linalg.norm(q)


class Rig:
    """bones, parent (indices), rest = [(rotation 3x3, translation)] local to the parent, virtual = {index: (source,
    target)}, tracks = the bone index of each of the template clip's tracks."""

    def __init__(self, legacy):
        skeleton = Package(legacy / SKELETON)
        start = skeleton.export('Skeleton')[2]
        r = Reader(skeleton.body, start)
        tags = skeleton.tags(r)
        if r.int32():
            r.at += 16
        count = r.int32()
        self.bones, self.parent = [], []
        for _ in range(count):
            self.bones.append(skeleton.name(r))
            self.parent.append(r.int32())
        assert r.int32() == count
        poses = [r.unpack('10d') for _ in range(count)]
        self.index = {name: i for i, name in enumerate(self.bones)}
        self.virtual = {}
        for k, item in enumerate(skeleton.structs(tags['VirtualBones'])):
            names = {key: skeleton.name(Reader(skeleton.body, tag[2])) for key, tag in item.items() if tag[0] == 'NameProperty'}
            self.virtual[count + k] = (self.index[names['SourceBoneName']], self.index[names['TargetBoneName']])

        clip = Package(legacy / TEMPLATE)
        export = clip.export('AnimSequence')
        r = Reader(clip.body, export[2])
        tags = clip.tags(r)
        # the rest pose the game retargets this clip from; the newest bones are only in the skeleton's own pose
        retarget = [transform(clip, t) for t in clip.structs(tags['RetargetSourceAssetReferencePose'])]
        self.rest = [(matrix(q), np.array(t)) for q, t, _ in retarget]
        self.rest += [(matrix(p[:4]), np.array(p[4:7])) for p in poses[len(retarget):]]
        # after the properties: object guid flag, guid, strip flags, "cooked" flag, raw size, then the track map
        at = r.at + 4 + 16 + 2 + 4 + 4
        tracks = struct.unpack_from('<i', clip.body, at)[0]
        self.tracks = list(struct.unpack_from(f'<{tracks}i', clip.body, at + 4))

    def pose(self, local):
        """Component space (rotation, position) of every bone from local transforms."""
        world = []
        for i, (turn, offset) in enumerate(local):
            p = self.parent[i]
            if p < 0:
                world.append((turn, offset))
            else:
                world.append((world[p][0] @ turn, world[p][1] + world[p][0] @ offset))
        return world
