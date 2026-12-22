#!/usr/bin/env python3
"""Builds the mod's asset files, ImprovedMovement/Paks/ImprovedMovement_P.{pak,utoc,ucas}, from the motion files in
anim/motions/ (vault_clip.py, roll_clip.py and wallkick_clip.py name them) and the game's own files: python3 build.py

Needs retoc (RETOC), the ACL tool (ACL_TOOL, build acl_tool.cpp) and the installed game (DUNE_PAKS). Nothing of the
game's is kept: its skeleton and the template clip are unpacked into a temporary folder.
"""
import os
import pathlib
import subprocess
import tempfile

import numpy as np

import clip
import rig as rigs
import roll_clip
import vault_clip
import wallkick_clip
from fbx import Motion
from retarget import Retarget

HOME = pathlib.Path.home()
RETOC = os.environ.get('RETOC', HOME / 'Downloads/Mods/Dune/tools/retoc-0.1.5/bin/retoc_cli-x86_64-unknown-linux-gnu/retoc')
PAKS = pathlib.Path(os.environ.get('DUNE_PAKS', HOME / 'Games/Steam/steamapps/common/DuneAwakening/DuneSandbox/Content/Paks'))
MOTIONS = pathlib.Path(__file__).resolve().parent / 'motions'
OUT = pathlib.Path(__file__).resolve().parent.parent / 'Paks'

# our clips' packages and names (vault_clip.py, roll_clip.py, wallkick_clip.py): as long as the template's, which is what rebuild() asks for.
# Scripts/main.lua loads them.
TEMPLATE_FOLDER, TEMPLATE_NAME = '/Game/Dune/Animations/Humans/Common/NoWeapon/', 'A_Human_Climb_Mantle_Up_01'
FOLDER = '/Game/ImprovedMovement/Animations/VaultClips/'


def unpack(work):
    for wanted in (rigs.SKELETON, rigs.TEMPLATE):
        subprocess.run([RETOC, 'to-legacy', '--version', 'UE5_2', '--filter', pathlib.Path(wanted).name, '--no-shaders',
                        '--no-script-objects', PAKS, work], check=True, stdout=subprocess.DEVNULL)


def tracks(rig, poses):
    """values[key, track, 10], rest[track, 10] and each track's parent track, for [local transforms per bone]."""
    rest_pose = rig.pose(rig.rest)
    rest_local = list(rig.rest)
    for k in sorted(rig.virtual):
        source, target = rig.virtual[k]
        turn, offset = rest_pose[source]
        rest_local.append((turn.T @ rest_pose[target][0], turn.T @ (rest_pose[target][1] - offset)))

    def row(transform):
        turn, offset = transform
        return [*rigs.quaternion(turn), *offset, 1.0, 1.0, 1.0]

    def parent(bone):
        bone = rig.virtual[bone][0] if bone in rig.virtual else rig.parent[bone]
        while bone >= 0 and bone not in rig.tracks:
            bone = rig.parent[bone]
        return rig.tracks.index(bone) if bone >= 0 else -1

    values = np.array([[row(local[b]) for b in rig.tracks] for local in poses], dtype=np.float32)
    rest = np.array([row(rest_local[b]) for b in rig.tracks], dtype=np.float32)
    return values, rest, [parent(b) for b in rig.tracks]


def worst_error(rig, values, rest, block):
    """The furthest a bone lands from where it was meant to be, in cm, once the block is decoded again."""
    _, decoded, left = clip.decode(block)
    worst = (0.0, rig.bones[0])
    for key in range(len(values)):
        poses = []
        for source, skipped in ((values[key], [0] * len(left)), (decoded[key], left)):
            local = list(rig.rest)
            for t, bone in enumerate(rig.tracks):
                if bone < len(rig.bones):
                    turn = rest[t, :4] if skipped[t] & 1 else source[t, :4]
                    offset = rest[t, 4:7] if skipped[t] & 2 else source[t, 4:7]
                    local[bone] = (rigs.matrix(turn), offset)
            poses.append(rig.pose(local))
        for i, (meant, got) in enumerate(zip(*poses)):
            worst = max(worst, (float(np.linalg.norm(meant[1] - got[1])), rig.bones[i]))
    for t, bone in enumerate(rig.tracks):  # the virtual bones are not in the pose
        if bone in rig.virtual and not left[t] & 2:
            worst = max(worst, (float(np.abs(decoded[:, t, 4:7] - values[:, t, 4:7]).max()), f'virtual {bone}'))
    return worst


def build(out=OUT):
    with tempfile.TemporaryDirectory() as temporary:
        temporary = pathlib.Path(temporary)
        legacy, tree = temporary / 'legacy', temporary / 'tree'
        unpack(legacy)
        rig = rigs.Rig(legacy)
        template = clip.Clip(legacy / rigs.TEMPLATE)
        motions = {}
        wanted = [(vault_clip, c) for c in (vault_clip.OVER, vault_clip.ONTO, vault_clip.CLIMB_RUN, vault_clip.CLIMB_SPRINT)]
        wanted += [(roll_clip, c) for c in roll_clip.rolls()]
        wanted += [(wallkick_clip, c) for c in wallkick_clip.kicks()]
        for kind, ours in wanted:
            motion = motions.setdefault(ours.motion, Motion(MOTIONS / ours.motion))
            keys = kind.keys(Retarget(rig, motion), ours)
            values, rest, parents = tracks(rig, [local for local, _ in keys])
            block = clip.encode(values, rest, parents, vault_clip.FPS)
            error, bone = worst_error(rig, values, rest, block)
            print(f'{ours.name}: {len(keys)} keys, {(len(keys) - 1) / vault_clip.FPS:.2f} s; '
                  f'worst bone off by {error:.2f} cm ({bone})')
            assert error < 0.5, 'the compressed motion is not the motion'

            head, body = clip.rebuild(template, block, len(keys), vault_clip.FPS,
                                      {TEMPLATE_FOLDER + TEMPLATE_NAME: FOLDER + ours.name, TEMPLATE_NAME: ours.name})
            target = tree / 'DuneSandbox/Content' / (FOLDER + ours.name).removeprefix('/Game/')
            target.parent.mkdir(parents=True, exist_ok=True)
            target.with_suffix('.uasset').write_bytes(head)
            target.with_suffix('.uexp').write_bytes(body)
        out.mkdir(exist_ok=True)
        for old in out.glob('ImprovedMovement_P.*'):
            old.unlink()
        subprocess.run([RETOC, 'to-zen', '--version', 'UE5_2', tree, out / 'ImprovedMovement_P.utoc'], check=True,
                       stdout=subprocess.DEVNULL)
    return out


if __name__ == '__main__':
    build()
