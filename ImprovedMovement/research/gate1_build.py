#!/usr/bin/env python3
"""Gate 1 of the animation pipeline: does the game read a container we made?

Takes the mantle clip as retoc unpacked it and builds a tree holding (a) the game's own clip with another length and
(b) a copy of it under a package and asset name of our own with a third length. retoc packs the tree; gate1_probe.lua
reads both lengths in the game. Game files stay out of the repository.

    retoc to-legacy --version UE5_2 --filter A_Human_Climb_Mantle_Up_01 --no-shaders <Content/Paks> <legacy>
    python3 -I gate1_build.py <legacy> <tree>
    retoc to-zen --version UE5_2 <tree> <out>/ImprovedMovementTest_P.utoc
"""
import pathlib
import struct
import sys

FOLDER = '/Game/Dune/Animations/Humans/Common/NoWeapon/'
NAME = 'A_Human_Climb_Mantle_Up_01'
OUR_FOLDER = '/Game/ImprovedMovement/Animations/GateTests1/'
OUR_NAME = 'A_IM_Gate_Test_Vault_Clip1'
LENGTH, OVERRIDE_LENGTH, COPY_LENGTH = 0.93333333730698, 0.9, 0.8


def file_of(tree, package, suffix):
    return tree / 'DuneSandbox' / 'Content' / (package.removeprefix('/Game/') + suffix)


def with_length(data, seconds):
    old = struct.pack('<f', LENGTH)
    assert data.count(old) == 1, 'the length is not there exactly once'
    return data.replace(old, struct.pack('<f', seconds))


def renamed(header):
    # same lengths, so every offset in the header stays right
    for old, new in ((FOLDER + NAME, OUR_FOLDER + OUR_NAME), (NAME, OUR_NAME)):
        assert len(old) == len(new), (old, new)
        assert old.encode() + b'\0' in header, old
        header = header.replace(old.encode() + b'\0', new.encode() + b'\0')
    return header


def main(legacy, tree):
    header = file_of(legacy, FOLDER + NAME, '.uasset').read_bytes()
    body = file_of(legacy, FOLDER + NAME, '.uexp').read_bytes()
    for package, head, seconds in ((FOLDER + NAME, header, OVERRIDE_LENGTH),
                                   (OUR_FOLDER + OUR_NAME, renamed(header), COPY_LENGTH)):
        out = file_of(tree, package, '.uasset')
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_bytes(head)
        out.with_suffix('.uexp').write_bytes(with_length(body, seconds))
        print(f'{package}: {seconds} s')


if __name__ == '__main__':
    main(pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]))
