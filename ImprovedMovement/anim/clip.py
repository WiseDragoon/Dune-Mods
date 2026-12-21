"""A cooked animation clip compressed with ACL: where its parts are, and running the ACL tool on them."""
import os
import pathlib
import struct
import subprocess
import tempfile

import numpy as np

from uasset import Package, Reader

ACL_TOOL = pathlib.Path(os.environ.get('ACL_TOOL', pathlib.Path.home() / 'Downloads/Mods/Dune/tools/acl-2.1.0/bin/acl_tool'))


class Clip(Package):
    """tags = the clip's properties; tracks = each track's bone index; rate and keys = the block's; block_at, block =
    where the ACL data starts in the .uexp and the data; keys_at = the codec's own key count, after the two names."""

    def __init__(self, path):
        super().__init__(path)
        export = self.export('AnimSequence')
        r = Reader(self.body, export[2])
        self.tags_of_clip = self.tags(r)
        if r.int32():  # object guid
            r.at += 16
        r.at += 16 + 2  # the raw data's guid, strip flags
        assert r.int32() == 1, 'not cooked compressed data'
        self.raw_size_at = r.at
        r.at += 4
        count = r.int32()
        self.tracks = list(struct.unpack_from(f'<{count}i', self.body, r.at))
        r.at += 4 * count
        assert r.int32() == 0, 'curves are not handled'
        self.size_at = r.at
        size = r.int32()
        assert r.int32() == 0, 'bulk data is not handled'
        self.block_at = r.at
        self.block = self.body[r.at:r.at + size]
        r.at += size
        self.codec = r.string()
        r.string()  # the curve codec
        curves = r.int32()
        r.at += curves
        self.keys_at = r.at
        self.keys = r.int32()
        assert self.codec.startswith('AnimBoneCompressionCodec_ACL'), self.codec
        assert struct.unpack_from('<I', self.block, 8)[0] == 0xAC11AC11, 'not an ACL block'


def decode(block):
    """(rate, values[key, track, 10], left out[track]) of an ACL block: rotation xyzw, translation, scale."""
    with tempfile.TemporaryDirectory() as folder:
        folder = pathlib.Path(folder)
        (folder / 'block').write_bytes(block)
        subprocess.run([ACL_TOOL, 'decode', folder / 'block', folder / 'pose'], check=True)
        data = (folder / 'pose').read_bytes()
    tracks, keys, rate = struct.unpack_from('<IIf', data)
    values = np.frombuffer(data, '<f4', tracks * keys * 10, 12).reshape(keys, tracks, 10)
    return rate, values, list(data[12 + values.nbytes:])


def encode(values, rest, parents, rate):
    """The ACL block for values[key, track, 10]. rest[track, 10] = what a track holds when its bone is not moved (left
    out of the block when it always does); parents[track] = the parent's track, -1 for none."""
    keys, tracks, _ = values.shape
    with tempfile.TemporaryDirectory() as folder:
        folder = pathlib.Path(folder)
        (folder / 'pose').write_bytes(struct.pack('<IIf', tracks, keys, rate) + struct.pack(f'<{tracks}i', *parents)
                                      + np.asarray(rest, '<f4').tobytes() + np.asarray(values, '<f4').tobytes())
        subprocess.run([ACL_TOOL, 'encode', folder / 'pose', folder / 'block'], check=True)
        return (folder / 'block').read_bytes()


def rebuild(clip, block, keys, rate, names):
    """(header, data) of the clip with another ACL block of `keys` keys. names = {old: new}, of equal lengths, so that
    nothing in the header moves."""
    export = clip.export('AnimSequence')
    grown = len(block) - len(clip.block)
    body = bytearray(clip.body[:clip.block_at] + block + clip.body[clip.block_at + len(clip.block):])
    struct.pack_into('<i', body, clip.size_at, len(block))
    struct.pack_into('<i', body, clip.keys_at + grown, keys)
    raw = struct.unpack_from('<i', body, clip.raw_size_at)[0]
    struct.pack_into('<i', body, clip.raw_size_at, raw * keys // clip.keys)
    struct.pack_into('<f', body, clip.tags_of_clip['SequenceLength'][2], (keys - 1) / rate)

    head = bytearray(clip.head)
    struct.pack_into('<q', head, export[4] + 28, export[3] + grown)  # the export's size
    end = struct.pack('<q', clip.header_size + len(clip.body) - 4)    # where bulk data would start: after the exports
    assert head.count(end) == 1, 'the bulk data offset is not there exactly once'
    head = head.replace(end, struct.pack('<q', clip.header_size + len(body) - 4))
    for old, new in names.items():
        assert len(old) == len(new), (old, new)
        assert old.encode() + b'\0' in head, old
        head = head.replace(old.encode() + b'\0', new.encode() + b'\0')
    return bytes(head), bytes(body)
